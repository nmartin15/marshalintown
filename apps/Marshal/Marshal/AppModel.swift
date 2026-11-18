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
  var isSample: Bool = false
}

struct EnvelopeTarget: Equatable {
  var caseId: String
  var kind: DocumentKind
  var isSample: Bool
}

struct LetterPage: Identifiable, Equatable {
  var id: String { filename }
  var title: String
  var body: String
  var filename: String
  var note: String
  var kind: ActionKind?
}

enum Screen: Equatable {
  case onboarding
  case capture
  case caseHome(caseId: String, libraryToken: UUID, isSample: Bool)
  case preview(CapturedPhoto, append: BillPages?)
  case previewEnvelope(CapturedPhoto, EnvelopeTarget)
  case chooseEnvelope(caseId: String, isSample: Bool)
  case facts(caseId: String, libraryToken: UUID, isSample: Bool)
  case match(caseId: String, libraryToken: UUID, isSample: Bool)
  case saved(BillPages)
  case reading(BillPages, layoutOcr: Bool)
  case classifyBill(
    caseId: String,
    documentId: String,
    libraryToken: UUID,
    isSample: Bool,
    suggested: DocumentKind?,
    hasChargeLines: Bool
  )
  case review(caseId: String, libraryToken: UUID, isSample: Bool)
  case results(caseId: String, libraryToken: UUID, isSample: Bool)
  case letter([LetterPage], returnTo: ReturnTarget)

  enum ReturnTarget: Equatable {
    case capture
    case saved(BillPages)
    case caseHome(caseId: String, libraryToken: UUID, isSample: Bool)
    case review(caseId: String, libraryToken: UUID, isSample: Bool)
    case results(caseId: String, libraryToken: UUID, isSample: Bool)
  }
}

enum AppPreferences {
  static let didCompleteProfileSetup = "MarshalDidCompleteProfileSetup"

  static var needsOnboarding: Bool {
    if ProcessInfo.processInfo.arguments.contains("-MarshalSkipOnboarding") { return false }
    return !UserDefaults.standard.bool(forKey: didCompleteProfileSetup)
  }

  static func markOnboardingDone() {
    UserDefaults.standard.set(true, forKey: didCompleteProfileSetup)
  }
}

@MainActor
final class AppModel: ObservableObject {
  @Published var screen: Screen = .capture
  @Published var errorMessage: String?
  @Published var showCamera = false
  @Published var showImporter = false
  @Published var pendingImportPassphrase: String?
  @Published var pendingEnvelope: EnvelopeTarget?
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
    if AppPreferences.needsOnboarding {
      screen = .onboarding
    }
  }

  func skipOnboarding() {
    AppPreferences.markOnboardingDone()
    screen = .capture
  }

  func saveOnboardingProfile(state: String, householdSize: Int, coverage: CoverageKind) async {
    errorMessage = nil
    do {
      let library = try await session.ensureLibrary()
      try await library.setProfile(
        HouseholdProfile(
          state: state.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "WA",
          householdSize: householdSize,
          coverage: coverage
        )
      )
      AppPreferences.markOnboardingDone()
      screen = .capture
    } catch {
      errorMessage = error.localizedDescription
    }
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
      screen = .review(caseId: caseId, libraryToken: resultsToken, isSample: true)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func useBundledSamplePhotos() async {
    await openBundledBillPhoto(
      name: "fake-itemized-bill",
      kind: .unknown,
      filename: "fake-itemized-bill.png",
      missingMessage: "The sample bill photo is missing from this build."
    )
  }

  func useBundledSampleSummary() async {
    await openBundledBillPhoto(
      name: "fake-summary-bill",
      kind: .unknown,
      filename: "fake-summary-bill.png",
      missingMessage: "The sample summary photo is missing from this build."
    )
  }

  private func openBundledBillPhoto(
    name: String,
    kind: DocumentKind,
    filename: String,
    missingMessage: String
  ) async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      guard let billData = bundledSampleData(name: name) else {
        throw ArchiveError(missingMessage)
      }
      let previewURL = try session.savePhotoPreview(billData)
      let library = try await session.ensureLibrary()
      let added = try await library.addDocument(
        kind: kind,
        filename: filename,
        mime: "image/png",
        bytes: billData,
        episode: Episode(
          providerName: "Northwater Hospital",
          facilityName: "Northwater Hospital",
          accountRef: "A-100",
          serviceStart: "2026-03-02",
          serviceEnd: "2026-03-02",
          zip: "98101",
          facilityKind: .hospital
        )
      )
      resultsLibrary = library
      screen = .saved(
        BillPages(
          caseId: added.caseId,
          documentId: added.document.id,
          pageCount: 1,
          photoURL: previewURL,
          isSample: true
        )
      )
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func openCaseHome(caseId: String, isSample: Bool) {
    resultsToken = UUID()
    screen = .caseHome(caseId: caseId, libraryToken: resultsToken, isSample: isSample)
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
            photoURL: previewURL,
            isSample: append.isSample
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

  func keepEnvelopePhoto(_ photo: CapturedPhoto, target: EnvelopeTarget) async {
    errorMessage = nil
    do {
      let previewURL = try session.savePhotoPreview(photo.data)
      let library = try await session.ensureLibrary()
      let added = try await library.addDocument(
        caseId: target.caseId,
        kind: target.kind,
        filename: filename(for: target.kind),
        mime: "image/jpeg",
        bytes: photo.data
      )
      pendingEnvelope = nil
      screen = .saved(
        BillPages(
          caseId: added.caseId,
          documentId: added.document.id,
          pageCount: 1,
          photoURL: previewURL,
          isSample: target.isSample
        )
      )
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func startEnvelope(caseId: String, kind: DocumentKind, isSample: Bool) {
    pendingEnvelope = EnvelopeTarget(caseId: caseId, kind: kind, isSample: isSample)
    showCamera = true
  }

  func useBundledSampleEob(caseId: String, isSample: Bool) async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      guard let eobData = bundledSampleData(name: "fake-eob") else {
        throw ArchiveError("The sample EOB photo is missing from this build.")
      }
      let previewURL = try session.savePhotoPreview(eobData)
      let library = try await session.ensureLibrary()
      resultsLibrary = library
      let added = try await library.addDocument(
        caseId: caseId,
        kind: .eob,
        filename: "fake-eob.png",
        mime: "image/png",
        bytes: eobData
      )
      screen = .saved(
        BillPages(
          caseId: added.caseId,
          documentId: added.document.id,
          pageCount: 1,
          photoURL: previewURL,
          isSample: isSample
        )
      )
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func finishBill(_ pages: BillPages, useLayoutOcr: Bool = false) async {
    errorMessage = nil
    guard !pages.caseId.isEmpty, !pages.documentId.isEmpty else {
      screen = .letter(
        [
          LetterPage(
            title: "Itemized bill",
            body: photoLetter,
            filename: "itemized-bill.txt",
            note: "Add your name before you send it. You decide.",
            kind: .requestItemizedBill
          ),
        ],
        returnTo: .saved(pages)
      )
      return
    }

    isBusy = true
    screen = .reading(pages, layoutOcr: useLayoutOcr)
    defer { isBusy = false }

    do {
      let library = try await session.ensureLibrary()
      let view = try await library.project(caseId: pages.caseId)
      let documentPages = view.pages.filter { $0.documentId == pages.documentId }.sorted { $0.index < $1.index }

      let layoutClient = useLayoutOcr ? LayoutOcrConfig.makeClient() : nil
      if useLayoutOcr && layoutClient == nil {
        throw ArchiveError("Cloud layout reading is not configured on this phone.")
      }
      let gated = layoutClient.map { DisclosureGatedLayoutReader(library: library, client: $0) }

      var allTokens: [OcrToken] = []
      var allLines: [LineDraft] = []
      var lineNumber = 1
      let reader: ExtractionReader
      let method: ExtractionMethod
      if let layoutClient {
        reader = ExtractionReader(vendor: layoutClient.vendor, model: layoutClient.model)
        method = .layoutOcr
      } else {
        reader = ExtractionReader(vendor: "apple-vision", model: "VNRecognizeTextRequest")
        method = .vision
      }

      for page in documentPages {
        guard let bytes = try await library.readBytes(path: page.blobPath) else { continue }
        let tokens: [OcrToken]
        if let gated {
          let result = try await gated.readPage(
            caseId: pages.caseId,
            documentId: pages.documentId,
            imageData: bytes,
            pageIndex: page.index
          )
          tokens = result.tokens
        } else {
          guard let image = UIImage(data: bytes) else { continue }
          tokens = try await VisionBillReader.tokens(from: image, pageIndex: page.index)
        }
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
              note: "Add your name before you send it. You decide.",
              kind: .requestItemizedBill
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
        method: method,
        reader: reader,
        warnings: allLines.isEmpty ? ["No charge lines could be grouped from the page text."] : nil,
        tokens: allTokens,
        totals: totals,
        lines: allLines
      )

      resultsLibrary = library
      resultsToken = UUID()
      let currentKind = view.documents.first(where: { $0.id == pages.documentId })?.kind ?? .unknown
      let suggested = documentKindHint(from: allTokens, lineDrafts: allLines)
      if currentKind == .unknown {
        screen = .classifyBill(
          caseId: pages.caseId,
          documentId: pages.documentId,
          libraryToken: resultsToken,
          isSample: pages.isSample,
          suggested: suggested,
          hasChargeLines: !allLines.isEmpty
        )
        return
      }

      await continueAfterClassify(
        caseId: pages.caseId,
        isSample: pages.isSample,
        hasChargeLines: !allLines.isEmpty
      )
    } catch {
      errorMessage = error.localizedDescription
      screen = .saved(pages)
    }
  }

  func confirmDocumentKind(
    caseId: String,
    documentId: String,
    kind: DocumentKind,
    isSample: Bool,
    hasChargeLines: Bool
  ) async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      let library: Library
      if let resultsLibrary {
        library = resultsLibrary
      } else {
        library = try await session.ensureLibrary()
        resultsLibrary = library
      }
      _ = try await library.updateDocumentKind(caseId: caseId, documentId: documentId, kind: kind)
      resultsToken = UUID()
      await continueAfterClassify(caseId: caseId, isSample: isSample, hasChargeLines: hasChargeLines)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func continueAfterClassify(caseId: String, isSample: Bool, hasChargeLines: Bool) async {
    do {
      let library: Library
      if let resultsLibrary {
        library = resultsLibrary
      } else {
        library = try await session.ensureLibrary()
        resultsLibrary = library
      }
      if hasChargeLines {
        screen = .review(caseId: caseId, libraryToken: resultsToken, isSample: isSample)
        return
      }
      _ = try await analyzeCase(library: library, caseId: caseId, analyzers: photoAnalyzers())
      resultsToken = UUID()
      screen = .results(caseId: caseId, libraryToken: resultsToken, isSample: isSample)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func confirmLine(_ line: ResolvedLine, caseId: String) async {
    errorMessage = nil
    guard let library = resultsLibrary else { return }
    do {
      _ = try await library.correctLine(
        caseId: caseId,
        lineId: line.id,
        field: .confidence,
        value: .string(Confidence.high.rawValue)
      )
      resultsToken = UUID()
      if case .review = screen {
        screen = .review(caseId: caseId, libraryToken: resultsToken, isSample: currentIsSample)
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func correctAmount(lineId: String, caseId: String, dollars: String) async {
    errorMessage = nil
    guard let library = resultsLibrary else { return }
    let cleaned = dollars.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
      .trimmingCharacters(in: .whitespaces)
    guard let value = Double(cleaned) else {
      errorMessage = "Enter the amount the way it is printed, like 450.00."
      return
    }
    let cents = Int((value * 100).rounded())
    do {
      _ = try await library.correctLine(
        caseId: caseId,
        lineId: lineId,
        field: .billedCents,
        value: .number(Double(cents))
      )
      _ = try await library.correctLine(
        caseId: caseId,
        lineId: lineId,
        field: .confidence,
        value: .string(Confidence.high.rawValue)
      )
      resultsToken = UUID()
      if case .review = screen {
        screen = .review(caseId: caseId, libraryToken: resultsToken, isSample: currentIsSample)
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func correctCode(lineId: String, caseId: String, code: String) async {
    errorMessage = nil
    guard let library = resultsLibrary else { return }
    let value = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    guard !value.isEmpty else {
      errorMessage = "Enter the code printed on the line."
      return
    }
    let system: CodeSystem = value.first?.isLetter == true ? .HCPCS : .CPT
    do {
      _ = try await library.correctLine(
        caseId: caseId,
        lineId: lineId,
        field: .code,
        value: .object([
          "system": .string(system.rawValue),
          "value": .string(value),
          "modifiers": .array([]),
        ])
      )
      _ = try await library.correctLine(
        caseId: caseId,
        lineId: lineId,
        field: .confidence,
        value: .string(Confidence.high.rawValue)
      )
      resultsToken = UUID()
      if case .review = screen {
        screen = .review(caseId: caseId, libraryToken: resultsToken, isSample: currentIsSample)
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func finishReview(caseId: String, isSample: Bool, zip: String? = nil) async {
    if let zip = zip?.trimmingCharacters(in: .whitespacesAndNewlines), !zip.isEmpty {
      do {
        let library: Library
        if let resultsLibrary {
          library = resultsLibrary
        } else {
          library = try await session.ensureLibrary()
          resultsLibrary = library
        }
        _ = try await library.updateEpisode(caseId: caseId, episode: Episode(zip: zip))
      } catch {
        errorMessage = error.localizedDescription
        return
      }
    }
    await reanalyze(caseId: caseId, isSample: isSample)
  }

  func openLatestCase() async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      let library = try await session.ensureLibrary()
      guard let caseId = try await library.listCaseIds().last else {
        errorMessage = "There is no case on this phone yet."
        return
      }
      resultsLibrary = library
      resultsToken = UUID()
      screen = .caseHome(caseId: caseId, libraryToken: resultsToken, isSample: false)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func continueFromCaseHome(caseId: String, isSample: Bool) async {
    errorMessage = nil
    do {
      let library: Library
      if let resultsLibrary {
        library = resultsLibrary
      } else {
        library = try await session.ensureLibrary()
        resultsLibrary = library
      }
      let view = try await library.project(caseId: caseId)
      resultsToken = UUID()
      if view.runs.isEmpty {
        if view.lines.isEmpty {
          errorMessage = "This case has pages, but no lines yet. Photograph a bill or use the sample photos."
          return
        }
        screen = .review(caseId: caseId, libraryToken: resultsToken, isSample: isSample)
      } else {
        screen = .results(caseId: caseId, libraryToken: resultsToken, isSample: isSample)
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func saveFacts(
    caseId: String,
    isSample: Bool,
    coverage: CoverageKind,
    careSetting: CareSetting?,
    network: NetworkStatus?,
    usedInsurance: Bool?,
    estimateDollars: String,
    initialBillDate: String,
    denialReason: String,
    appealDeadline: String,
    payerName: String,
    zip: String
  ) async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      let library: Library
      if let resultsLibrary {
        library = resultsLibrary
      } else {
        library = try await session.ensureLibrary()
        resultsLibrary = library
      }

      var profile = try await library.getProfile()
      profile.coverage = coverage
      if profile.state == nil { profile.state = "WA" }
      try await library.setProfile(profile)

      let episode = Episode(
        payerName: payerName.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
        zip: zip.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
        careSetting: careSetting,
        network: network
      )
      _ = try await library.updateEpisode(caseId: caseId, episode: episode)

      if let usedInsurance {
        _ = try await library.assertFact(caseId: caseId, key: "usedInsurance", value: .bool(usedInsurance))
      }
      if let cents = dollarsToCents(estimateDollars) {
        _ = try await library.assertFact(caseId: caseId, key: "goodFaithEstimateCents", value: .number(Double(cents)))
      }
      if let date = initialBillDate.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
        _ = try await library.assertFact(caseId: caseId, key: "initialBillDate", value: .string(date))
      }
      if let reason = denialReason.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
        _ = try await library.assertFact(caseId: caseId, key: "denialReason", value: .string(reason))
      }
      if let deadline = appealDeadline.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
        _ = try await library.assertFact(caseId: caseId, key: "appealDeadline", value: .string(deadline))
      }

      await reanalyze(caseId: caseId, isSample: isSample)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func letterPages(for view: CaseView) -> [LetterPage] {
    let today = ISO8601DateFormatter().string(from: Date())
    var pages: [LetterPage] = []
    let dispute = disputeProviderLetter(view: view, today: today)
    let card = callCard(view: view, today: today)
    let itemized = itemizedBillLetter(view: view, today: today)
    let charity = charityCareLetter(view: view, today: today)
    let gfe = gfeDisputeLetter(view: view, today: today)
    let nsa = nsaInquiryLetter(view: view, today: today)
    let appeal = appealDenialLetter(view: view, today: today)
    let kinds = Set(view.runs.last?.findings.flatMap(\.supportsActions) ?? [])
    let send = "Add your name before you send it. You decide."
    if let body = dispute.body {
      pages.append(LetterPage(title: "The charge", body: body, filename: "question-a-charge.txt", note: send, kind: .disputeProviderBill))
    }
    if let body = card.body {
      pages.append(LetterPage(title: "Call card", body: body, filename: "call-card.txt", note: "Keep this if you call. You decide what to say.", kind: .disputeProviderBill))
    }
    if let body = itemized.body, kinds.contains(.requestItemizedBill) || view.lines.isEmpty {
      pages.append(LetterPage(title: "Itemized bill", body: body, filename: "itemized-bill.txt", note: send, kind: .requestItemizedBill))
    }
    if let body = charity.body {
      pages.append(LetterPage(title: "Charity care", body: body, filename: "charity-care.txt", note: send, kind: .requestCharityCare))
    }
    if let body = gfe.body {
      pages.append(LetterPage(title: "Good faith estimate", body: body, filename: "gfe-dispute.txt", note: send, kind: .gfeDispute))
    }
    if let body = nsa.body {
      pages.append(LetterPage(title: "Surprise bill", body: body, filename: "surprise-bill.txt", note: send, kind: .nsaComplaint))
    }
    if let body = appeal.body {
      pages.append(LetterPage(title: "Appeal", body: body, filename: "appeal.txt", note: send, kind: .appealInsurerDenial))
    }
    return pages
  }

  func recordSharedLetter(caseId: String, page: LetterPage) async {
    guard let kind = page.kind, let library = resultsLibrary else { return }
    do {
      let view = try await library.project(caseId: caseId)
      guard let runId = view.runs.last?.id else { return }
      let action = try await library.saveAction(
        caseId: caseId,
        kind: kind,
        basedOnRunId: runId,
        body: page.body
      )
      _ = try await library.markActionSent(caseId: caseId, actionId: action.id)
      resultsToken = UUID()
    } catch {
      // Sharing still works even if the archive write fails.
      errorMessage = error.localizedDescription
    }
  }

  func applyLineMatch(caseId: String, billLineId: String, eobLineId: String) async {
    errorMessage = nil
    guard let library = resultsLibrary else { return }
    do {
      _ = try await library.assertFact(
        caseId: caseId,
        key: lineMatchAssertionKey(billLineId: billLineId),
        value: .string(eobLineId)
      )
      resultsToken = UUID()
      if case .match = screen {
        screen = .match(caseId: caseId, libraryToken: resultsToken, isSample: currentIsSample)
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func applyHighConfidenceMatches(caseId: String) async {
    errorMessage = nil
    guard let library = resultsLibrary else { return }
    do {
      let view = try await library.project(caseId: caseId)
      for proposal in proposeLineMatches(view) where proposal.confidence == .high {
        if recordedEobMatch(billLineId: proposal.billLineId, assertions: view.assertions) != nil { continue }
        _ = try await library.assertFact(
          caseId: caseId,
          key: lineMatchAssertionKey(billLineId: proposal.billLineId),
          value: .string(proposal.eobLineId)
        )
      }
      resultsToken = UUID()
      if case .match = screen {
        screen = .match(caseId: caseId, libraryToken: resultsToken, isSample: currentIsSample)
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func exportArchive(passphrase: String?) async -> URL? {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      return try await session.exportBundleFile(passphrase: passphrase)
    } catch {
      errorMessage = error.localizedDescription
      return nil
    }
  }

  func importArchive(url: URL, passphrase: String?) async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      try await session.importBundleFile(url: url, passphrase: passphrase)
      resultsLibrary = session.library
      resultsToken = UUID()
      if let caseId = try await session.library?.listCaseIds().last {
        screen = .results(caseId: caseId, libraryToken: resultsToken, isSample: false)
      } else {
        screen = .capture
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func reanalyze(caseId: String, isSample: Bool) async {
    errorMessage = nil
    isBusy = true
    defer { isBusy = false }
    do {
      let library: Library
      if let resultsLibrary {
        library = resultsLibrary
      } else {
        library = try await session.ensureLibrary()
        resultsLibrary = library
      }
      let view = try await library.project(caseId: caseId)
      for proposal in proposeLineMatches(view) where proposal.confidence == .high {
        if recordedEobMatch(billLineId: proposal.billLineId, assertions: view.assertions) != nil { continue }
        _ = try await library.assertFact(
          caseId: caseId,
          key: lineMatchAssertionKey(billLineId: proposal.billLineId),
          value: .string(proposal.eobLineId)
        )
      }
      _ = try await analyzeCase(
        library: library,
        caseId: caseId,
        analyzers: photoAnalyzers()
      )
      resultsToken = UUID()
      screen = .results(caseId: caseId, libraryToken: resultsToken, isSample: isSample)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private var currentIsSample: Bool {
    switch screen {
    case .review(_, _, let isSample), .results(_, _, let isSample), .chooseEnvelope(_, let isSample),
         .facts(_, _, let isSample), .match(_, _, let isSample), .caseHome(_, _, let isSample):
      return isSample
    case .saved(let pages):
      return pages.isSample
    default:
      return false
    }
  }
}

private func bundledSampleData(name: String) -> Data? {
  let candidates = [
    Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "SampleBills"),
    Bundle.main.url(forResource: name, withExtension: "png"),
  ]
  for url in candidates {
    if let url, let data = try? Data(contentsOf: url) { return data }
  }
  return nil
}

private extension String {
  var nilIfEmpty: String? {
    let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }
}

private func dollarsToCents(_ raw: String) -> Int? {
  let cleaned = raw.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
    .trimmingCharacters(in: .whitespaces)
  guard !cleaned.isEmpty, let value = Double(cleaned) else { return nil }
  return Int((value * 100).rounded())
}

private func filename(for kind: DocumentKind) -> String {
  switch kind {
  case .itemizedBill: return "itemized.jpg"
  case .eob: return "eob.jpg"
  case .denial: return "denial.jpg"
  case .goodFaithEstimate: return "estimate.jpg"
  case .summaryBill: return "statement.jpg"
  case .other, .unknown: return "reply.jpg"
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
    EobMatchAnalyzer(),
  ]
}
