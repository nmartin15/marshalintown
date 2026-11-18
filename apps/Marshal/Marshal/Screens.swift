import MarshalAnalyze
import MarshalRecords
import SwiftUI
import UIKit

struct CaptureScreen: View {
  @ObservedObject var model: AppModel
  @State private var showExport = false
  @State private var showImport = false
  @State private var passphrase = ""
  @State private var exportURL: URL?
  @State private var showShare = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("MARSHAL")
        .font(.system(size: 13, weight: .bold, design: .default))
        .tracking(2.4)
        .foregroundStyle(MarshalTheme.lime)
        .padding(.top, 8)

      Text("Photograph\nyour bill.")
        .font(.system(size: 52, weight: .bold))
        .foregroundStyle(MarshalTheme.white)
        .padding(.top, 18)

      Text("One page at a time. It stays on this phone.")
        .font(.system(size: 18))
        .foregroundStyle(Color(white: 0.78))
        .padding(.top, 16)

      Spacer()

      Button {
        model.showCamera = true
      } label: {
        ZStack {
          Circle()
            .fill(MarshalTheme.lime)
            .frame(width: 96, height: 96)
          CameraGlyph()
        }
      }
      .frame(maxWidth: .infinity)
      .accessibilityLabel("Take photo")

      Text("Take photo")
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(MarshalTheme.white)
        .frame(maxWidth: .infinity)
        .padding(.top, 14)

      Button("See a sample") {
        Task { await model.openSample() }
      }
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(Color(white: 0.64))
      .frame(maxWidth: .infinity)
      .padding(.top, 22)

      Button("Use sample photos") {
        Task { await model.useBundledSamplePhotos() }
      }
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(Color(white: 0.64))
      .frame(maxWidth: .infinity)
      .padding(.top, 12)

      Button("Use sample summary") {
        Task { await model.useBundledSampleSummary() }
      }
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(Color(white: 0.64))
      .frame(maxWidth: .infinity)
      .padding(.top, 12)
      .accessibilityLabel("Use sample summary")

      Button("Open your case") {
        Task { await model.openLatestCase() }
      }
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(Color(white: 0.64))
      .frame(maxWidth: .infinity)
      .padding(.top, 12)

      Button("Export archive") { showExport = true }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color(white: 0.64))
        .frame(maxWidth: .infinity)
        .padding(.top, 12)

      Button("Import archive") { showImport = true }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color(white: 0.64))
        .frame(maxWidth: .infinity)
        .padding(.top, 12)

      if let url = model.session.lastPhotoURL {
        Button("Your last photo") {
          model.screen = .saved(
            BillPages(caseId: "", documentId: "", pageCount: 1, photoURL: url)
          )
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color(white: 0.64))
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
      }

      Text("Educational. Not legal, medical, or financial advice.")
        .font(.system(size: 13))
        .foregroundStyle(Color(white: 0.54))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
        .padding(.bottom, 8)
    }
    .padding(.horizontal, 28)
    .background(MarshalTheme.desk.ignoresSafeArea())
    .alert("Export archive", isPresented: $showExport) {
      SecureField("Passphrase (optional)", text: $passphrase)
      Button("Export") {
        Task {
          if let url = await model.exportArchive(passphrase: passphrase.nilIfEmpty) {
            exportURL = url
            showShare = true
          }
          passphrase = ""
        }
      }
      Button("Cancel", role: .cancel) { passphrase = "" }
    } message: {
      Text("A passphrase encrypts the copy. Marshal cannot recover it.")
    }
    .alert("Import archive", isPresented: $showImport) {
      SecureField("Passphrase if encrypted", text: $passphrase)
      Button("Choose file") {
        model.pendingImportPassphrase = passphrase.nilIfEmpty
        passphrase = ""
        model.showImporter = true
      }
      Button("Cancel", role: .cancel) { passphrase = "" }
    } message: {
      Text("This replaces the archive on this phone.")
    }
    .sheet(isPresented: $showShare) {
      if let exportURL {
        ActivityView(url: exportURL)
      }
    }
  }
}

private extension String {
  var nilIfEmpty: String? {
    let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }
}

struct ActivityView: UIViewControllerRepresentable {
  let url: URL

  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [url], applicationActivities: nil)
  }

  func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct PreviewScreen: View {
  let photo: CapturedPhoto
  let onUse: () -> Void
  let onRetake: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Image(uiImage: photo.preview)
        .resizable()
        .scaledToFill()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()

      VStack(spacing: 10) {
        Button(action: onUse) {
          Text("Use this photo")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(MarshalTheme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(MarshalTheme.lime, in: Capsule())
        }
        Button(action: onRetake) {
          Text("Retake")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(MarshalTheme.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .overlay(Capsule().stroke(Color(white: 0.23), lineWidth: 1))
        }
      }
      .padding(.horizontal, 18)
      .padding(.top, 12)
      .padding(.bottom, 22)
      .background(MarshalTheme.desk)
    }
    .background(MarshalTheme.desk.ignoresSafeArea())
  }
}

struct SavedScreen: View {
  let pages: BillPages
  let canAdd: Bool
  let layoutOcrAvailable: Bool
  let onAdd: () -> Void
  let onReadOnDevice: () -> Void
  let onSendForLayout: () -> Void
  let onHome: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button("Back", action: onHome)
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
        Spacer()
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if let image = UIImage(contentsOfFile: pages.photoURL.path) {
            Image(uiImage: image)
              .resizable()
              .scaledToFill()
              .frame(maxWidth: .infinity)
              .frame(height: 280)
              .clipped()
              .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
          }

          Text(pages.pageCount == 1 ? "Page 1 is on this phone." : "\(pages.pageCount) pages are on this phone.")
            .font(.system(size: 36, weight: .bold))
            .foregroundStyle(MarshalTheme.ink)

          Text(
            canAdd
              ? "A hospital bill is usually a stack. Add the next page, including the itemized charges. Stop when the whole bill is here."
              : "This photo is still on this phone."
          )
          .font(.system(size: 18))
          .foregroundStyle(MarshalTheme.ink.opacity(0.9))
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 200)
      }

      VStack(spacing: 10) {
        if canAdd {
          Button("Add another page", action: onAdd)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(MarshalTheme.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(MarshalTheme.ink, in: Capsule())
        }
        Button(layoutOcrAvailable ? "Read on this phone" : "That's the whole bill", action: onReadOnDevice)
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 16)
          .background(layoutOcrAvailable ? MarshalTheme.quietWash : Color.clear, in: Capsule())
        if layoutOcrAvailable {
          Button("Send pages for layout read", action: onSendForLayout)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(MarshalTheme.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(MarshalTheme.ink, in: Capsule())
          Text("A disclosure is logged before each page leaves this phone. You choose.")
            .font(.system(size: 13))
            .foregroundStyle(MarshalTheme.muted)
            .multilineTextAlignment(.center)
        }
      }
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
      .background(MarshalTheme.paper)
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }
}

struct ReadingScreen: View {
  let layoutOcr: Bool

  var body: some View {
    VStack(spacing: 16) {
      ProgressView()
        .tint(MarshalTheme.ink)
      Text(layoutOcr ? "Sending pages for layout read…" : "Reading the pages…")
        .font(.system(size: 20, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
      Text(
        layoutOcr
          ? "Each page is logged in the disclosure list before it is sent. Tokens come back to this phone."
          : "The text stays on this phone. Nothing is sent."
      )
        .font(.system(size: 16))
        .foregroundStyle(MarshalTheme.muted)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(MarshalTheme.paper.ignoresSafeArea())
  }
}

struct ClassifyBillScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String
  let documentId: String
  let isSample: Bool
  let suggested: DocumentKind?
  let hasChargeLines: Bool

  @State private var selection: DocumentKind

  init(
    model: AppModel,
    caseId: String,
    documentId: String,
    isSample: Bool,
    suggested: DocumentKind?,
    hasChargeLines: Bool
  ) {
    self.model = model
    self.caseId = caseId
    self.documentId = documentId
    self.isSample = isSample
    self.suggested = suggested
    self.hasChargeLines = hasChargeLines
    let initial: DocumentKind
    if suggested == .summaryBill || suggested == .itemizedBill {
      initial = suggested!
    } else {
      initial = .itemizedBill
    }
    _selection = State(initialValue: initial)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button("Back") { model.screen = .capture }
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text("Bill type")
          .font(.system(size: 18, weight: .bold))
        Spacer()
        Color.clear.frame(width: 40)
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          Text("What kind of bill is this?")
            .font(.system(size: 32, weight: .bold))
            .foregroundStyle(MarshalTheme.ink)
            .accessibilityLabel("What kind of bill is this?")

          Text(
            suggestedLabel
              ?? "A summary is a balance page. An itemized bill lists each code and charge. Pick the closest match."
          )
          .font(.system(size: 17))
          .foregroundStyle(MarshalTheme.ink.opacity(0.9))

          kindButton(
            kind: .summaryBill,
            title: "Summary statement",
            detail: "Totals and amount due, without every procedure code."
          )
          kindButton(
            kind: .itemizedBill,
            title: "Itemized bill",
            detail: "Line-by-line charges with codes, dates, and amounts."
          )
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 140)
      }

      Button {
        Task {
          await model.confirmDocumentKind(
            caseId: caseId,
            documentId: documentId,
            kind: selection,
            isSample: isSample,
            hasChargeLines: hasChargeLines
          )
        }
      } label: {
        Text(model.isBusy ? "Saving…" : "Continue")
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(MarshalTheme.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 16)
          .background(MarshalTheme.ink, in: Capsule())
      }
      .disabled(model.isBusy)
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
      .accessibilityLabel("Continue")
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }

  private var suggestedLabel: String? {
    switch suggested {
    case .summaryBill:
      return "From the page text, this looks like a summary. Confirm or change that below."
    case .itemizedBill:
      return "From the page text, this looks itemized. Confirm or change that below."
    default:
      return nil
    }
  }

  private func kindButton(kind: DocumentKind, title: String, detail: String) -> some View {
    let selected = selection == kind
    return Button {
      selection = kind
    } label: {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(title)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(MarshalTheme.ink)
          Spacer()
          if selected {
            Text("Selected")
              .font(.system(size: 12, weight: .bold))
              .foregroundStyle(MarshalTheme.good)
          }
        }
        Text(detail)
          .font(.system(size: 15))
          .foregroundStyle(Color(white: 0.25))
          .multilineTextAlignment(.leading)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        selected ? MarshalTheme.quietWash : MarshalTheme.white,
        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(selected ? MarshalTheme.ink : Color(white: 0.82), lineWidth: selected ? 2 : 1)
      )
    }
    .accessibilityLabel(title)
  }
}

struct ReviewScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String
  let isSample: Bool
  @State private var view: CaseView?
  @State private var editing: ResolvedLine?
  @State private var amountText = ""
  @State private var codeText = ""
  @State private var zipText = ""

  var body: some View {
    Group {
      if let view {
        reviewBody(view: view)
      } else {
        Text("Loading lines…")
          .font(.system(size: 18))
          .foregroundStyle(MarshalTheme.muted)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(MarshalTheme.paper.ignoresSafeArea())
      }
    }
    .task(id: "\(caseId)-\(model.resultsToken)") {
      guard let library = model.resultsLibrary else { return }
      view = try? await library.project(caseId: caseId)
      if zipText.isEmpty, let zip = view?.episode.zip {
        zipText = zip
      }
    }
    .sheet(item: $editing) { line in
      NavigationStack {
        Form {
          Section("Printed code") {
            TextField("Code", text: $codeText)
              .textInputAutocapitalization(.characters)
          }
          Section("Amount on the page") {
            TextField("450.00", text: $amountText)
              .keyboardType(.decimalPad)
          }
          Text("Your correction outranks the phone’s reading.")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .navigationTitle("Fix line \(line.lineNumber)")
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { editing = nil }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("Save") {
              Task {
                if !codeText.trimmingCharacters(in: .whitespaces).isEmpty {
                  await model.correctCode(lineId: line.id, caseId: caseId, code: codeText)
                }
                if !amountText.trimmingCharacters(in: .whitespaces).isEmpty {
                  await model.correctAmount(lineId: line.id, caseId: caseId, dollars: amountText)
                }
                editing = nil
              }
            }
          }
        }
      }
      .presentationDetents([.medium])
    }
  }

  @ViewBuilder
  private func reviewBody(view: CaseView) -> some View {
    let unsure = view.lines.filter {
      $0.confidence == .low || $0.reads?.contains(where: { $0.confidence == .low }) == true
    }
    VStack(spacing: 0) {
      HStack {
        Button("Back") {
          model.openCaseHome(caseId: caseId, isSample: isSample)
        }
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text("Check the lines")
          .font(.system(size: 18, weight: .bold))
        Spacer()
        Color.clear.frame(width: 56, height: 1)
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text(
            unsure.isEmpty
              ? "These are the charges the phone read. Confirm a line if it matches the page, or fix it."
              : "Some numbers were hard to read. Compare them to the page before you continue."
          )
          .font(.system(size: 17))
          .foregroundStyle(MarshalTheme.ink.opacity(0.9))

          VStack(alignment: .leading, spacing: 6) {
            Text("ZIP for local prices")
              .font(.system(size: 13, weight: .bold))
              .foregroundStyle(MarshalTheme.muted)
            TextField("98101", text: $zipText)
              .keyboardType(.numberPad)
              .font(.system(size: 20, weight: .semibold))
              .padding(.horizontal, 14)
              .padding(.vertical, 12)
              .background(MarshalTheme.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text("Local price checks need a ZIP. Use the hospital ZIP from the bill when you can.")
              .font(.system(size: 14))
              .foregroundStyle(MarshalTheme.muted)
          }

          ForEach(view.lines, id: \.id) { line in
            let shaky = line.confidence == .low
              || line.reads?.contains(where: { $0.confidence == .low }) == true
            VStack(alignment: .leading, spacing: 8) {
              HStack {
                Text("Line \(line.lineNumber)")
                  .font(.system(size: 13, weight: .bold))
                  .foregroundStyle(shaky ? MarshalTheme.hot : MarshalTheme.muted)
                Spacer()
                if shaky {
                  Text("Check page")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(MarshalTheme.hot)
                } else if line.correctedFields.contains(.confidence) || !line.correctedFields.isEmpty {
                  Text("Confirmed")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(MarshalTheme.good)
                }
              }
              Text(line.code?.value ?? "No code")
                .font(.system(size: 22, weight: .bold))
              if let description = line.descriptionFromBill, !description.isEmpty {
                Text(description)
                  .font(.system(size: 16))
                  .foregroundStyle(Color(white: 0.2))
              }
              Text(line.billedCents.map(formatCents) ?? "No amount")
                .font(.system(size: 18, weight: .semibold))
              HStack(spacing: 10) {
                Button("Looks right") {
                  Task { await model.confirmLine(line, caseId: caseId) }
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(MarshalTheme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(MarshalTheme.quietWash, in: Capsule())

                Button("Fix") {
                  editing = line
                  codeText = line.code?.value ?? ""
                  amountText = line.billedCents.map { String(format: "%.2f", Double($0) / 100) } ?? ""
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(MarshalTheme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .overlay(Capsule().stroke(Color(white: 0.75), lineWidth: 1))
              }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
              shaky ? MarshalTheme.hotWash : MarshalTheme.white,
              in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
          }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 140)
      }

      Button {
        Task { await model.finishReview(caseId: caseId, isSample: isSample, zip: zipText) }
      } label: {
        Text(model.isBusy ? "Checking…" : "Continue")
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(MarshalTheme.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 16)
          .background(MarshalTheme.ink, in: Capsule())
      }
      .disabled(model.isBusy)
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }
}

struct ChooseEnvelopeScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String
  let isSample: Bool

  private let options: [(DocumentKind, String, String)] = [
    (.itemizedBill, "Itemized bill", "The detailed charge list from the hospital."),
    (.eob, "Explanation of benefits", "The plan’s page that is not a bill."),
    (.summaryBill, "Another statement", "A balance due or follow-up bill."),
    (.denial, "Denial", "A letter that says a claim was denied."),
    (.other, "Other reply", "Any other envelope for this same case."),
  ]

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button("Back") {
          model.screen = .results(caseId: caseId, libraryToken: model.resultsToken, isSample: isSample)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text("Add to this case")
          .font(.system(size: 18, weight: .bold))
        Spacer()
        Color.clear.frame(width: 40)
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("Photograph the next envelope onto the same case. The checks will run again.")
            .font(.system(size: 17))
            .foregroundStyle(MarshalTheme.ink.opacity(0.9))

          Button {
            Task { await model.useBundledSampleEob(caseId: caseId, isSample: isSample) }
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              Text("Use sample EOB photo")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(MarshalTheme.ink)
              Text("Invented explanation of benefits — no camera needed.")
                .font(.system(size: 15))
                .foregroundStyle(MarshalTheme.muted)
                .multilineTextAlignment(.leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MarshalTheme.quietWash, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
          }
          .accessibilityLabel("Use sample EOB photo")

          ForEach(options, id: \.0) { kind, title, subtitle in
            Button {
              model.startEnvelope(caseId: caseId, kind: kind, isSample: isSample)
            } label: {
              VStack(alignment: .leading, spacing: 4) {
                Text(title)
                  .font(.system(size: 20, weight: .bold))
                  .foregroundStyle(MarshalTheme.ink)
                Text(subtitle)
                  .font(.system(size: 15))
                  .foregroundStyle(MarshalTheme.muted)
                  .multilineTextAlignment(.leading)
              }
              .padding(16)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(MarshalTheme.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .accessibilityLabel(title)
          }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 40)
      }
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }
}

struct ResultsScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String
  let isSample: Bool
  @State private var view: CaseView?

  var body: some View {
    Group {
      if let view, let run = view.runs.last {
        resultsBody(view: view, run: run)
      } else {
        Text("Reading the bill…")
          .font(.system(size: 18))
          .foregroundStyle(MarshalTheme.muted)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(MarshalTheme.paper.ignoresSafeArea())
      }
    }
    .task(id: "\(caseId)-\(model.resultsToken)") {
      guard let library = model.resultsLibrary else { return }
      view = try? await library.project(caseId: caseId)
    }
  }

  @ViewBuilder
  private func resultsBody(view: CaseView, run: AnalysisRun) -> some View {
    VStack(spacing: 0) {
      HStack {
        Button("Back") {
          model.openCaseHome(caseId: caseId, isSample: isSample)
        }
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text(view.episode.providerName ?? "Your bill")
          .font(.system(size: 18, weight: .bold))
        Spacer()
        if isSample {
          Text("Sample")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(MarshalTheme.lime)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(MarshalTheme.ink, in: Capsule())
        } else {
          Color.clear.frame(width: 56, height: 1)
        }
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text(formatCents(run.summary.possibleErrorCents))
            .font(.system(size: 56, weight: .bold))
            .foregroundStyle(MarshalTheme.ink)
          Text("might be a billing mistake.")
            .font(.system(size: 18))
            .padding(.bottom, 8)

          HStack(spacing: 10) {
            stat(formatOptional(run.summary.billedCents), "Billed")
            stat(formatOptional(run.summary.amountDueCents), "This paper says you owe")
          }

          if view.documents.count > 1 {
            Text("\(view.documents.count) documents on this case.")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(MarshalTheme.muted)
          }

          if view.episode.zip == nil || view.episode.zip?.isEmpty == true {
            Text("Add a ZIP under Add facts (or on the line-check screen) so local price checks can run. Without it, only national figures show.")
              .font(.system(size: 15))
              .foregroundStyle(Color(red: 0.54, green: 0.35, blue: 0))
              .padding(14)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(MarshalTheme.warmWash, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          }

          let priceRows = run.benchmarks.filter { $0.status == .matched || $0.status == .unmatched }
          if !priceRows.isEmpty {
            Text("Price check")
              .font(.system(size: 20, weight: .bold))
              .padding(.top, 8)
            if let zip = view.episode.zip, !zip.isEmpty {
              Text("ZIP \(zip)")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MarshalTheme.muted)
            }
            ForEach(priceRows, id: \.lineId) { benchmark in
              PriceCheckRow(benchmark: benchmark, line: view.lines.first { $0.id == benchmark.lineId })
            }
          }

          ForEach(run.findings) { finding in
            FindingCard(finding: finding)
          }

          ForEach(run.protections.filter(showProtection)) { protection in
            ProtectionCard(protection: protection)
          }

          if !run.deadlines.isEmpty {
            Text("Dates to watch")
              .font(.system(size: 20, weight: .bold))
              .padding(.top, 8)
            ForEach(run.deadlines, id: \.id) { deadline in
              DeadlineCard(deadline: deadline)
            }
          }

          if !view.disclosures.isEmpty {
            Text("Left this phone")
              .font(.system(size: 20, weight: .bold))
              .padding(.top, 8)
            ForEach(view.disclosures) { disclosure in
              DisclosureCard(disclosure: disclosure)
            }
          }

          let steps = nextSteps(for: view)
          if !steps.isEmpty {
            Text("Next steps")
              .font(.system(size: 20, weight: .bold))
              .padding(.top, 8)
            ForEach(steps) { step in
              NextStepCard(step: step)
            }
          }

          Text(
            isSample
              ? "Price checks use a sample file with synthetic local markups, not Medicare or your insurer’s contract. This is educational. It is not legal, medical, or financial advice."
              : "Numbers came from text on the page, on this phone. Price checks use a sample file with synthetic local markups, not Medicare or your insurer’s contract. This is educational. It is not legal, medical, or financial advice."
          )
            .font(.system(size: 13))
            .foregroundStyle(MarshalTheme.muted)
            .padding(.top, 8)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 220)
      }

      VStack(spacing: 10) {
        let pages = model.letterPages(for: view)
        if !pages.isEmpty {
          Button(pages.count > 1 ? "See the letters" : "See the letter") {
            model.screen = .letter(
              pages,
              returnTo: .results(caseId: caseId, libraryToken: model.resultsToken, isSample: isSample)
            )
          }
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(MarshalTheme.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 16)
          .background(MarshalTheme.ink, in: Capsule())
        }

        Button("Add facts") {
          model.screen = .facts(caseId: caseId, libraryToken: model.resultsToken, isSample: isSample)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .overlay(Capsule().stroke(Color(white: 0.75), lineWidth: 1))

        if !eobLines(in: view).isEmpty {
          Button("Match EOB lines") {
            model.screen = .match(caseId: caseId, libraryToken: model.resultsToken, isSample: isSample)
          }
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
          .overlay(Capsule().stroke(Color(white: 0.75), lineWidth: 1))
        }

        Button("Add a later envelope") {
          model.screen = .chooseEnvelope(caseId: caseId, isSample: isSample)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .overlay(Capsule().stroke(Color(white: 0.75), lineWidth: 1))
      }
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }

  private func stat(_ value: String, _ label: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(value)
        .font(.system(size: 20, weight: .bold))
      Text(label)
        .font(.system(size: 13))
        .foregroundStyle(MarshalTheme.muted)
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(MarshalTheme.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

struct LetterScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String?
  let pages: [LetterPage]
  let onBack: () -> Void
  @State private var index = 0

  var body: some View {
    let page = pages[min(index, pages.count - 1)]
    VStack(spacing: 0) {
      HStack {
        Button("Back", action: onBack)
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text(page.title)
          .font(.system(size: 18, weight: .bold))
        Spacer()
        Color.clear.frame(width: 40)
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      if pages.count > 1 {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { itemIndex, item in
              Button(item.title) { index = itemIndex }
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(itemIndex == index ? MarshalTheme.white : MarshalTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(itemIndex == index ? MarshalTheme.ink : MarshalTheme.quietWash, in: Capsule())
            }
          }
          .padding(.horizontal, 18)
        }
      }

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text(page.body)
            .font(.system(size: 16))
            .foregroundStyle(MarshalTheme.ink)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MarshalTheme.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

          Text(page.note)
            .font(.system(size: 13))
            .foregroundStyle(MarshalTheme.muted)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 140)
      }

      ShareLink(item: page.body, subject: Text(page.title), message: Text(page.filename)) {
        Text("Share letter")
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(MarshalTheme.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 16)
          .background(MarshalTheme.ink, in: Capsule())
      }
      .simultaneousGesture(
        TapGesture().onEnded {
          guard let caseId else { return }
          Task { await model.recordSharedLetter(caseId: caseId, page: page) }
        }
      )
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }
}

struct DeadlineCard: View {
  let deadline: Deadline

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Deadline")
        .font(.system(size: 12, weight: .bold))
        .tracking(0.6)
        .textCase(.uppercase)
        .foregroundStyle(MarshalTheme.hot)
      Text(deadline.title)
        .font(.system(size: 20, weight: .bold))
      if let dueOn = deadline.dueOn {
        Text(dueOn)
          .font(.system(size: 18, weight: .semibold))
      }
      Text(deadline.reason)
        .font(.system(size: 16))
        .foregroundStyle(Color(white: 0.16))
        .padding(.top, 2)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(MarshalTheme.hotWash, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
  }
}

struct DisclosureCard: View {
  let disclosure: Disclosure

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Disclosure")
        .font(.system(size: 12, weight: .bold))
        .tracking(0.6)
        .textCase(.uppercase)
        .foregroundStyle(MarshalTheme.muted)
      Text(disclosure.vendor)
        .font(.system(size: 20, weight: .bold))
      Text(disclosure.purpose.replacingOccurrences(of: "_", with: " "))
        .font(.system(size: 16))
        .foregroundStyle(Color(white: 0.16))
      Text(disclosure.at)
        .font(.system(size: 13))
        .foregroundStyle(MarshalTheme.muted)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(MarshalTheme.quietWash, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
  }
}

struct NextStepCard: View {
  let step: NextStep

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(step.letterReady ? "Letter ready" : "Letter not ready")
        .font(.system(size: 12, weight: .bold))
        .tracking(0.6)
        .textCase(.uppercase)
        .foregroundStyle(step.letterReady ? MarshalTheme.good : MarshalTheme.muted)
      Text(step.title)
        .font(.system(size: 20, weight: .bold))
      Text(step.detail)
        .font(.system(size: 16))
        .foregroundStyle(Color(white: 0.16))
        .padding(.top, 2)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      step.letterReady ? MarshalTheme.goodWash : MarshalTheme.quietWash,
      in: RoundedRectangle(cornerRadius: 20, style: .continuous)
    )
  }
}

struct MatchScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String
  let isSample: Bool
  @State private var view: CaseView?

  var body: some View {
    Group {
      if let view {
        matchBody(view: view)
      } else {
        Text("Loading lines…")
          .font(.system(size: 18))
          .foregroundStyle(MarshalTheme.muted)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(MarshalTheme.paper.ignoresSafeArea())
      }
    }
    .task(id: "\(caseId)-\(model.resultsToken)") {
      guard let library = model.resultsLibrary else { return }
      view = try? await library.project(caseId: caseId)
    }
  }

  @ViewBuilder
  private func matchBody(view: CaseView) -> some View {
    let proposals = proposeLineMatches(view)
    let bills = billLines(in: view)
    let eobs = eobLines(in: view)
    VStack(spacing: 0) {
      HStack {
        Button("Back") {
          model.screen = .results(caseId: caseId, libraryToken: model.resultsToken, isSample: isSample)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text("Match lines")
          .font(.system(size: 18, weight: .bold))
        Spacer()
        Color.clear.frame(width: 40)
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("Pair each bill charge with the same line on the explanation of benefits. High-confidence pairs use the same code and date.")
            .font(.system(size: 17))
            .foregroundStyle(MarshalTheme.ink.opacity(0.9))

          if !proposals.filter({ $0.confidence == .high }).isEmpty {
            Button("Accept clear matches") {
              Task { await model.applyHighConfidenceMatches(caseId: caseId) }
            }
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(MarshalTheme.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(MarshalTheme.ink, in: Capsule())
          }

          ForEach(bills, id: \.id) { bill in
            let recorded = recordedEobMatch(billLineId: bill.id, assertions: view.assertions)
            let proposal = proposals.first { $0.billLineId == bill.id }
            VStack(alignment: .leading, spacing: 8) {
              Text("Bill line \(bill.lineNumber)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MarshalTheme.muted)
              Text(bill.code?.value ?? "No code")
                .font(.system(size: 22, weight: .bold))
              Text(bill.billedCents.map(formatCents) ?? "No amount")
                .font(.system(size: 17, weight: .semibold))
              if let recorded, let eob = eobs.first(where: { $0.id == recorded }) {
                Text("Matched to EOB line \(eob.lineNumber)")
                  .font(.system(size: 15, weight: .semibold))
                  .foregroundStyle(MarshalTheme.good)
              } else if let proposal {
                Text(proposal.reason)
                  .font(.system(size: 15))
                  .foregroundStyle(Color(white: 0.2))
                Button("Match to EOB line \(eobs.first(where: { $0.id == proposal.eobLineId })?.lineNumber ?? 0)") {
                  Task {
                    await model.applyLineMatch(
                      caseId: caseId,
                      billLineId: proposal.billLineId,
                      eobLineId: proposal.eobLineId
                    )
                  }
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(MarshalTheme.ink)
              } else {
                Text("No automatic pair yet.")
                  .font(.system(size: 15))
                  .foregroundStyle(MarshalTheme.muted)
              }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MarshalTheme.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
          }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 140)
      }

      Button {
        Task { await model.finishReview(caseId: caseId, isSample: isSample) }
      } label: {
        Text(model.isBusy ? "Checking…" : "Save matches and check again")
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(MarshalTheme.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 16)
          .background(MarshalTheme.ink, in: Capsule())
      }
      .disabled(model.isBusy)
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }
}

struct FactsScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String
  let isSample: Bool

  @State private var coverage: CoverageKind = .unknown
  @State private var careSetting: CareSetting = .unknown
  @State private var network: NetworkStatus = .unknown
  @State private var usedInsurance: TriState = .unknown
  @State private var estimateDollars = ""
  @State private var initialBillDate = ""
  @State private var denialReason = ""
  @State private var appealDeadline = ""
  @State private var payerName = ""
  @State private var zipText = ""

  private enum TriState: String, CaseIterable {
    case unknown = "Not sure"
    case yes = "Yes"
    case no = "No"
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button("Back") {
          model.screen = .results(caseId: caseId, libraryToken: model.resultsToken, isSample: isSample)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text("Facts")
          .font(.system(size: 18, weight: .bold))
        Spacer()
        Color.clear.frame(width: 40)
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      Form {
        Section("Coverage") {
          Picker("Coverage", selection: $coverage) {
            Text("Not sure").tag(CoverageKind.unknown)
            Text("Self-pay").tag(CoverageKind.selfPay)
            Text("Uninsured").tag(CoverageKind.uninsured)
            Text("Employer or commercial").tag(CoverageKind.fullyInsured)
            Text("Self-funded plan").tag(CoverageKind.selfFunded)
            Text("Medicare").tag(CoverageKind.medicare)
            Text("Medicaid").tag(CoverageKind.medicaid)
          }
          Picker("Did you use insurance?", selection: $usedInsurance) {
            ForEach(TriState.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }
        }
        Section("Visit") {
          TextField("ZIP for local prices", text: $zipText)
            .keyboardType(.numberPad)
          Picker("Kind of visit", selection: $careSetting) {
            Text("Not sure").tag(CareSetting.unknown)
            Text("Emergency").tag(CareSetting.emergency)
            Text("Scheduled").tag(CareSetting.scheduled)
            Text("Ground ambulance").tag(CareSetting.groundAmbulance)
          }
          Picker("Network", selection: $network) {
            Text("Not sure").tag(NetworkStatus.unknown)
            Text("In network").tag(NetworkStatus.in)
            Text("Out of network").tag(NetworkStatus.out)
          }
        }
        Section("Good faith estimate") {
          TextField("Estimate dollars", text: $estimateDollars)
            .keyboardType(.decimalPad)
          TextField("First bill date (YYYY-MM-DD)", text: $initialBillDate)
            .textInputAutocapitalization(.never)
        }
        Section("Denial appeal") {
          TextField("Insurer or plan name", text: $payerName)
          TextField("Denial reason", text: $denialReason)
          TextField("Appeal deadline (YYYY-MM-DD)", text: $appealDeadline)
            .textInputAutocapitalization(.never)
        }
      }

      Button {
        Task {
          await model.saveFacts(
            caseId: caseId,
            isSample: isSample,
            coverage: coverage,
            careSetting: careSetting == .unknown ? nil : careSetting,
            network: network == .unknown ? nil : network,
            usedInsurance: usedInsurance == .unknown ? nil : usedInsurance == .yes,
            estimateDollars: estimateDollars,
            initialBillDate: initialBillDate,
            denialReason: denialReason,
            appealDeadline: appealDeadline,
            payerName: payerName,
            zip: zipText
          )
        }
      } label: {
        Text(model.isBusy ? "Saving…" : "Save and check again")
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(MarshalTheme.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 16)
          .background(MarshalTheme.ink, in: Capsule())
      }
      .disabled(model.isBusy)
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
    .task {
      guard let library = model.resultsLibrary,
            let view = try? await library.project(caseId: caseId)
      else { return }
      coverage = view.profile.coverage
      careSetting = view.episode.careSetting ?? .unknown
      network = view.episode.network ?? .unknown
      payerName = view.episode.payerName ?? ""
      zipText = view.episode.zip ?? ""
      if let used = latestAssertion(view.assertions, key: "usedInsurance")?.value.boolValue {
        usedInsurance = used ? .yes : .no
      }
      if let cents = latestAssertion(view.assertions, key: "goodFaithEstimateCents")?.value.intValue {
        estimateDollars = String(format: "%.2f", Double(cents) / 100)
      }
      initialBillDate = latestAssertion(view.assertions, key: "initialBillDate")?.value.stringValue ?? ""
      denialReason = latestAssertion(view.assertions, key: "denialReason")?.value.stringValue ?? ""
      appealDeadline = latestAssertion(view.assertions, key: "appealDeadline")?.value.stringValue ?? ""
    }
  }
}

struct FindingCard: View {
  let finding: Finding

  var body: some View {
    let hot = finding.severity == .likelyError
    VStack(alignment: .leading, spacing: 6) {
      Text(hot ? "Likely a mistake" : "Worth a question")
        .font(.system(size: 12, weight: .bold))
        .tracking(0.6)
        .textCase(.uppercase)
        .foregroundStyle(hot ? MarshalTheme.hot : Color(red: 0.54, green: 0.35, blue: 0))
      Text(finding.title)
        .font(.system(size: 20, weight: .bold))
      Text(finding.explanation)
        .font(.system(size: 16))
        .foregroundStyle(Color(white: 0.16))
        .padding(.top, 2)
      if !finding.evidence.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          ForEach(Array(finding.evidence.enumerated()), id: \.offset) { _, item in
            HStack(alignment: .firstTextBaseline) {
              Text(item.label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MarshalTheme.muted)
              Spacer(minLength: 8)
              Text(item.value)
                .font(.system(size: 14, weight: .semibold))
                .multilineTextAlignment(.trailing)
            }
          }
        }
        .padding(.top, 6)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(hot ? MarshalTheme.hotWash : MarshalTheme.warmWash, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
  }
}

struct PriceCheckRow: View {
  let benchmark: Benchmark
  let line: ResolvedLine?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(lineTitle)
          .font(.system(size: 16, weight: .bold))
        Spacer()
        Text(qualityLabel)
          .font(.system(size: 12, weight: .bold))
          .foregroundStyle(MarshalTheme.muted)
      }
      if let billed = line?.billedCents {
        Text("Billed \(formatCents(billed))")
          .font(.system(size: 15))
      }
      if let medicare = benchmark.medicareCents {
        Text("Loaded benchmark \(formatCents(medicare))")
          .font(.system(size: 15))
          .foregroundStyle(Color(white: 0.2))
      }
      if let market = benchmark.marketCents, let markup = benchmark.markupMultiplier, markup != 1 {
        Text("Typical local estimate \(formatCents(market)) (×\(formatMarkup(markup)))")
          .font(.system(size: 15, weight: .semibold))
      }
      if let ratio = benchmark.billedToMarket {
        Text("\(ratio)× the typical local estimate")
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(ratio >= 3 ? MarshalTheme.hot : MarshalTheme.muted)
      }
      if benchmark.status == .unmatched, let note = benchmark.limitations.first {
        Text(note)
          .font(.system(size: 13))
          .foregroundStyle(MarshalTheme.muted)
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(MarshalTheme.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  private var lineTitle: String {
    let number = line.map { "Line \($0.lineNumber)" } ?? "Line"
    let code = line?.code?.value ?? "no code"
    return "\(number) · \(code)"
  }

  private var qualityLabel: String {
    switch benchmark.matchQuality {
    case .localityAdjusted: return "Local"
    case .nationalUnadjusted: return "National"
    case .none: return "No match"
    }
  }
}

private func formatMarkup(_ value: Double) -> String {
  if value == value.rounded() { return String(Int(value)) }
  let text = String(format: "%.1f", value)
  return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
}

struct ProtectionCard: View {
  let protection: Protection

  var body: some View {
    let good = protection.applies == .yes
    VStack(alignment: .leading, spacing: 6) {
      Text(good ? "Might wipe out the balance" : "Maybe")
        .font(.system(size: 12, weight: .bold))
        .tracking(0.6)
        .textCase(.uppercase)
        .foregroundStyle(good ? MarshalTheme.good : MarshalTheme.muted)
      Text(protection.title)
        .font(.system(size: 20, weight: .bold))
      Text(good ? shortCharity(protection) : protection.explanation)
        .font(.system(size: 16))
        .foregroundStyle(Color(white: 0.16))
        .padding(.top, 2)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(good ? MarshalTheme.goodWash : MarshalTheme.quietWash, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
  }
}

struct CameraGlyph: View {
  var body: some View {
    RoundedRectangle(cornerRadius: 6, style: .continuous)
      .stroke(MarshalTheme.ink, lineWidth: 3)
      .frame(width: 36, height: 28)
      .overlay {
        Circle()
          .stroke(MarshalTheme.ink, lineWidth: 3)
          .frame(width: 12, height: 12)
      }
  }
}

private func showProtection(_ protection: Protection) -> Bool {
  if protection.applies == .no { return false }
  return protection.id == "wa-charity-care" || protection.id == "nsa-balance-billing"
}

private func shortCharity(_ protection: Protection) -> String {
  let amount = protection.estimatedDiscountCents.map { " About \(formatCents($0)) of what this paper says you owe." } ?? ""
  return "Washington may require a write-off of what you owe the hospital.\(amount) You still apply. The hospital checks your income. This sample uses a made-up hospital, not the state list."
}

private func formatOptional(_ cents: Int?) -> String {
  cents.map(formatCents) ?? "—"
}

struct OnboardingScreen: View {
  @ObservedObject var model: AppModel
  @State private var state = "WA"
  @State private var householdSize = 1
  @State private var coverage: CoverageKind = .unknown

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("MARSHAL")
        .font(.system(size: 13, weight: .bold))
        .tracking(2.4)
        .foregroundStyle(MarshalTheme.lime)
        .padding(.top, 8)

      Text("A few facts\nabout you.")
        .font(.system(size: 44, weight: .bold))
        .foregroundStyle(MarshalTheme.white)
        .padding(.top, 18)

      Text("Optional. Used for charity-care and coverage hints. Skip anytime.")
        .font(.system(size: 17))
        .foregroundStyle(Color(white: 0.78))
        .padding(.top, 14)

      VStack(alignment: .leading, spacing: 18) {
        VStack(alignment: .leading, spacing: 8) {
          Text("State")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color(white: 0.64))
          TextField("WA", text: $state)
            .textInputAutocapitalization(.characters)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(MarshalTheme.white)
            .padding(14)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }

        Stepper(value: $householdSize, in: 1...12) {
          Text("Household size: \(householdSize)")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(MarshalTheme.white)
        }

        VStack(alignment: .leading, spacing: 8) {
          Text("Coverage")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color(white: 0.64))
          Picker("Coverage", selection: $coverage) {
            Text("Not sure").tag(CoverageKind.unknown)
            Text("Self-pay").tag(CoverageKind.selfPay)
            Text("Uninsured").tag(CoverageKind.uninsured)
            Text("Employer or commercial").tag(CoverageKind.fullyInsured)
            Text("Self-funded plan").tag(CoverageKind.selfFunded)
            Text("Medicare").tag(CoverageKind.medicare)
            Text("Medicaid").tag(CoverageKind.medicaid)
          }
          .pickerStyle(.menu)
          .tint(MarshalTheme.lime)
        }
      }
      .padding(.top, 28)

      Spacer(minLength: 12)

      Button("Save and continue") {
        Task {
          await model.saveOnboardingProfile(
            state: state,
            householdSize: householdSize,
            coverage: coverage
          )
        }
      }
      .font(.system(size: 17, weight: .bold))
      .foregroundStyle(MarshalTheme.ink)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 16)
      .background(MarshalTheme.lime, in: Capsule())

      Button("Skip for now") {
        model.skipOnboarding()
      }
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(Color(white: 0.64))
      .frame(maxWidth: .infinity)
      .padding(.top, 16)
      .padding(.bottom, 8)
    }
    .padding(.horizontal, 28)
    .background(MarshalTheme.desk.ignoresSafeArea())
  }
}

struct CaseHomeScreen: View {
  @ObservedObject var model: AppModel
  let caseId: String
  let isSample: Bool
  @State private var view: CaseView?

  var body: some View {
    Group {
      if let view {
        caseBody(view: view)
      } else {
        Text("Opening your case…")
          .font(.system(size: 18))
          .foregroundStyle(MarshalTheme.muted)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(MarshalTheme.paper.ignoresSafeArea())
      }
    }
    .task(id: "\(caseId)-\(model.resultsToken)") {
      guard let library = model.resultsLibrary else { return }
      view = try? await library.project(caseId: caseId)
    }
  }

  @ViewBuilder
  private func caseBody(view: CaseView) -> some View {
    VStack(spacing: 0) {
      HStack {
        Button("Home") { model.screen = .capture }
          .font(.system(size: 16, weight: .bold))
          .foregroundStyle(MarshalTheme.ink)
        Spacer()
        Text("Your case")
          .font(.system(size: 18, weight: .bold))
        Spacer()
        if isSample {
          Text("Sample")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(MarshalTheme.lime)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(MarshalTheme.ink, in: Capsule())
        } else {
          Color.clear.frame(width: 56, height: 1)
        }
      }
      .padding(.horizontal, 18)
      .padding(.top, 18)
      .padding(.bottom, 8)

      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          Text(view.episode.providerName ?? "Open case")
            .font(.system(size: 36, weight: .bold))
            .foregroundStyle(MarshalTheme.ink)

          Text(caseStatusLabel(view.status))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(MarshalTheme.muted)

          if let account = view.episode.accountRef {
            Text("Account \(account)")
              .font(.system(size: 15))
              .foregroundStyle(MarshalTheme.muted)
          }

          Text("Documents")
            .font(.system(size: 20, weight: .bold))
            .padding(.top, 8)

          if view.documents.isEmpty {
            Text("No pages yet.")
              .font(.system(size: 16))
              .foregroundStyle(MarshalTheme.muted)
          } else {
            ForEach(view.documents, id: \.id) { document in
              VStack(alignment: .leading, spacing: 4) {
                Text(documentKindLabel(document.kind))
                  .font(.system(size: 17, weight: .semibold))
                Text(document.filename)
                  .font(.system(size: 14))
                  .foregroundStyle(MarshalTheme.muted)
              }
              .padding(14)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(MarshalTheme.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
          }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 180)
      }

      VStack(spacing: 10) {
        Button(view.runs.isEmpty ? "Check the lines" : "See findings") {
          Task { await model.continueFromCaseHome(caseId: caseId, isSample: isSample) }
        }
        .font(.system(size: 17, weight: .bold))
        .foregroundStyle(MarshalTheme.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(MarshalTheme.ink, in: Capsule())

        Button("Add facts") {
          model.screen = .facts(caseId: caseId, libraryToken: model.resultsToken, isSample: isSample)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .overlay(Capsule().stroke(Color(white: 0.75), lineWidth: 1))

        Button("Add a later envelope") {
          model.screen = .chooseEnvelope(caseId: caseId, isSample: isSample)
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(MarshalTheme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .overlay(Capsule().stroke(Color(white: 0.75), lineWidth: 1))
      }
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
    }
    .background(MarshalTheme.paper.ignoresSafeArea())
  }
}

private func documentKindLabel(_ kind: DocumentKind) -> String {
  switch kind {
  case .summaryBill: return "Summary bill"
  case .itemizedBill: return "Itemized bill"
  case .eob: return "Explanation of benefits"
  case .goodFaithEstimate: return "Good faith estimate"
  case .denial: return "Denial"
  case .other: return "Other document"
  case .unknown: return "Bill page"
  }
}

private func caseStatusLabel(_ status: CaseStatus) -> String {
  switch status {
  case .empty: return "Empty case"
  case .needsExtraction: return "Needs a read"
  case .needsItemizedBill: return "Needs an itemized bill"
  case .readyToAnalyze: return "Ready to check"
  case .analyzed: return "Findings ready"
  }
}
