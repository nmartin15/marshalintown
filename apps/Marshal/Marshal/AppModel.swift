import Foundation
import MarshalAnalyze
import MarshalFixtures
import MarshalRecords
import SwiftUI
import UIKit

struct CapturedPhoto: Equatable {
  let data: Data
  let preview: UIImage

  static func == (lhs: CapturedPhoto, rhs: CapturedPhoto) -> Bool {
    lhs.data == rhs.data
  }
}

struct BillPages: Equatable {
  var caseId: String
  var documentId: String
  var pageCount: Int
  var photoURL: URL
}

struct LetterPage: Identifiable, Equatable {
  var id: String { filename }
  var title: String
  var body: String
  var filename: String
  var note: String
}

enum Screen: Equatable {
  case capture
  case preview(CapturedPhoto, append: BillPages?)
  case saved(BillPages)
  case reading(BillPages)
  case results(caseId: String, libraryToken: UUID, isSample: Bool)
  case letter([LetterPage], returnTo: ReturnTarget)

  enum ReturnTarget: Equatable {
    case capture
    case saved(BillPages)
    case results(caseId: String, libraryToken: UUID, isSample: Bool)
  }
}

@MainActor
final class AppModel: ObservableObject {
  @Published var screen: Screen = .capture
  @Published var errorMessage: String?
  @Published var showCamera = false
  @Published var resultsLibrary: Library?
  @Published var resultsToken = UUID()
  @Published var isBusy = false

  let session = ArchiveSession()

  let photoLetter = """
  Hello,

  Please send me an itemized bill for this care. List every charge on its own line, with the date, the code, the units, and the amount.

  Account number:
  Dates of service:

  I will add my name and address before I send this.

  Thank you.
  """

  func bootstrap() async {
    await session.loadOrCreate()
  }

  func openSample() async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      let library = try await loadDemoLibrary()
      guard let caseId = try await library.listCaseIds().first else {
        throw ArchiveError("The sample bill did not open.")
      }
      resultsLibrary = library
      resultsToken = UUID()
      screen = .results(caseId: caseId, libraryToken: resultsToken, isSample: true)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func keepPhoto(_ photo: CapturedPhoto, append: BillPages?) async {
    errorMessage = nil
    do {
      let previewURL = try session.savePhotoPreview(photo.data)
      let library = try await session.ensureLibrary()
      if let append {
        _ = try await library.addPage(
          caseId: append.caseId,
          documentId: append.documentId,
          filename: "page-\(append.pageCount + 1).jpg",
          mime: "image/jpeg",
          bytes: photo.data
        )
        screen = .saved(
          BillPages(
            caseId: append.caseId,
            documentId: append.documentId,
            pageCount: append.pageCount + 1,
            photoURL: previewURL
          )
        )
        return
      }
      let added = try await library.addDocument(
        kind: .unknown,
        filename: "bill.jpg",
        mime: "image/jpeg",
        bytes: photo.data
      )
      screen = .saved(
        BillPages(
          caseId: added.caseId,
          documentId: added.document.id,
          pageCount: 1,
          photoURL: previewURL
        )
      )
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func finishBill(_ pages: BillPages) async {
    errorMessage = nil
    guard !pages.caseId.isEmpty, !pages.documentId.isEmpty else {
      screen = .letter(
        [
          LetterPage(
            title: "Itemized bill",
            body: photoLetter,
            filename: "itemized-bill.txt",
            note: "Add your name before you send it. You decide."
          ),
        ],
        returnTo: .saved(pages)
      )
      return
    }

    isBusy = true
    screen = .reading(pages)
    defer { isBusy = false }

    do {
      let library = try await session.ensureLibrary()
      let view = try await library.project(caseId: pages.caseId)
      let documentPages = view.pages.filter { $0.documentId == pages.documentId }.sorted { $0.index < $1.index }

      var allTokens: [OcrToken] = []
      var allLines: [LineDraft] = []
      var lineNumber = 1

      for page in documentPages {
        guard let bytes = try await library.readBytes(path: page.blobPath),
              let image = UIImage(data: bytes)
        else { continue }
        let tokens = try await VisionBillReader.tokens(from: image, pageIndex: page.index)
        allTokens.append(contentsOf: tokens)
        let drafts = linesFromTokens(tokens, pageIndex: page.index)
        for var draft in drafts {
          draft.lineNumber = lineNumber
          draft.provenance = Provenance(
            documentId: pages.documentId,
            pageIndex: page.index,
            pageId: page.id,
            box: draft.provenance?.box
          )
          allLines.append(draft)
          lineNumber += 1
        }
      }

      let hints = episodeHintsFromTokens(allTokens)
      _ = try await library.updateEpisode(caseId: pages.caseId, episode: hints)

      if allLines.isEmpty && allTokens.isEmpty {
        screen = .letter(
          [
            LetterPage(
              title: "Itemized bill",
              body: photoLetter,
              filename: "itemized-bill.txt",
              note: "Add your name before you send it. You decide."
            ),
          ],
          returnTo: .saved(pages)
        )
        return
      }

      let totals = totalsFromTokens(allTokens)
      _ = try await library.saveExtraction(
        caseId: pages.caseId,
        documentId: pages.documentId,
        method: .vision,
        reader: ExtractionReader(vendor: "apple-vision", model: "VNRecognizeTextRequest"),
        warnings: allLines.isEmpty ? ["No charge lines could be grouped from the page text."] : nil,
        tokens: allTokens,
        totals: totals,
        lines: allLines
      )

      _ = try await analyzeCase(
        library: library,
        caseId: pages.caseId,
        analyzers: photoAnalyzers()
      )

      resultsLibrary = library
      resultsToken = UUID()
      screen = .results(caseId: pages.caseId, libraryToken: resultsToken, isSample: false)
    } catch {
      errorMessage = error.localizedDescription
      screen = .saved(pages)
    }
  }

  func letterPages(for view: CaseView) -> [LetterPage] {
    let today = ISO8601DateFormatter().string(from: Date())
    var pages: [LetterPage] = []
    let dispute = disputeProviderLetter(view: view, today: today)
    let card = callCard(view: view, today: today)
    let itemized = itemizedBillLetter(view: view, today: today)
    let charity = charityCareLetter(view: view, today: today)
    let kinds = Set(view.runs.last?.findings.flatMap(\.supportsActions) ?? [])
    let send = "Add your name before you send it. You decide."
    if let body = dispute.body {
      pages.append(LetterPage(title: "The charge", body: body, filename: "question-a-charge.txt", note: send))
    }
    if let body = card.body {
      pages.append(LetterPage(title: "Call card", body: body, filename: "call-card.txt", note: "Keep this if you call. You decide what to say."))
    }
    if let body = itemized.body, kinds.contains(.requestItemizedBill) || view.lines.isEmpty {
      pages.append(LetterPage(title: "Itemized bill", body: body, filename: "itemized-bill.txt", note: send))
    }
    if let body = charity.body {
      pages.append(LetterPage(title: "Charity care", body: body, filename: "charity-care.txt", note: send))
    }
    return pages
  }
}

private func photoAnalyzers() -> [any Analyzer] {
  [
    ItemizedBillAnalyzer(),
    ConfidenceAnalyzer(),
    DuplicateAnalyzer(),
    MathAnalyzer(),
    MedicareAnalyzer(schedule: sampleSchedule),
    CharityCareAnalyzer(directory: demoDirectory),
    FederalAnalyzer(),
  ]
}
