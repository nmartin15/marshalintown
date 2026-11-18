import SwiftUI
import UniformTypeIdentifiers
import UIKit

@main
struct MarshalApp: App {
  @StateObject private var model = AppModel()

  var body: some Scene {
    WindowGroup {
      RootView(model: model)
        .task { await model.bootstrap() }
        .fileImporter(
          isPresented: $model.showImporter,
          allowedContentTypes: [.json, .data],
          allowsMultipleSelection: false
        ) { result in
          guard case .success(let urls) = result, let url = urls.first else { return }
          let passphrase = model.pendingImportPassphrase
          model.pendingImportPassphrase = nil
          Task { await model.importArchive(url: url, passphrase: passphrase) }
        }
        .fullScreenCover(isPresented: $model.showCamera) {
          CameraPicker(
            source: UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary,
            onImage: { image in
              model.showCamera = false
              guard let data = image.jpegData(compressionQuality: 0.9) else { return }
              let photo = CapturedPhoto(data: data, preview: image)
              if let envelope = model.pendingEnvelope {
                model.screen = .previewEnvelope(photo, envelope)
                return
              }
              if case .saved(let pages) = model.screen, !pages.documentId.isEmpty {
                model.screen = .preview(photo, append: pages)
              } else {
                model.screen = .preview(photo, append: nil)
              }
            },
            onCancel: {
              model.showCamera = false
              if let envelope = model.pendingEnvelope {
                model.pendingEnvelope = nil
                model.screen = .chooseEnvelope(caseId: envelope.caseId, isSample: envelope.isSample)
              }
            }
          )
          .ignoresSafeArea()
        }
    }
  }
}

struct RootView: View {
  @ObservedObject var model: AppModel

  var body: some View {
    ZStack(alignment: .top) {
      content
      if let errorMessage = model.errorMessage {
        Text(errorMessage)
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(MarshalTheme.hot)
          .padding(12)
          .background(MarshalTheme.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: 12))
          .padding()
      }
      if model.isBusy, case .review = model.screen {
        Color.black.opacity(0.08).ignoresSafeArea()
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch model.screen {
    case .onboarding:
      OnboardingScreen(model: model)
    case .capture:
      CaptureScreen(model: model)
    case .caseHome(let caseId, _, let isSample):
      CaseHomeScreen(model: model, caseId: caseId, isSample: isSample)
    case .preview(let photo, let append):
      PreviewScreen(
        photo: photo,
        onUse: {
          Task { await model.keepPhoto(photo, append: append) }
        },
        onRetake: {
          if let append {
            model.screen = .saved(append)
          } else {
            model.screen = .capture
          }
        }
      )
    case .previewEnvelope(let photo, let target):
      PreviewScreen(
        photo: photo,
        onUse: {
          Task { await model.keepEnvelopePhoto(photo, target: target) }
        },
        onRetake: {
          model.pendingEnvelope = target
          model.showCamera = true
        }
      )
    case .chooseEnvelope(let caseId, let isSample):
      ChooseEnvelopeScreen(model: model, caseId: caseId, isSample: isSample)
    case .facts(let caseId, _, let isSample):
      FactsScreen(model: model, caseId: caseId, isSample: isSample)
    case .match(let caseId, _, let isSample):
      MatchScreen(model: model, caseId: caseId, isSample: isSample)
    case .saved(let pages):
      SavedScreen(
        pages: pages,
        canAdd: !pages.documentId.isEmpty,
        layoutOcrAvailable: LayoutOcrConfig.isConfigured,
        onAdd: { model.showCamera = true },
        onReadOnDevice: {
          Task { await model.finishBill(pages, useLayoutOcr: false) }
        },
        onSendForLayout: {
          Task { await model.finishBill(pages, useLayoutOcr: true) }
        },
        onHome: { model.screen = .capture }
      )
    case .reading(_, let layoutOcr):
      ReadingScreen(layoutOcr: layoutOcr)
    case .classifyBill(let caseId, let documentId, _, let isSample, let suggested, let hasChargeLines):
      ClassifyBillScreen(
        model: model,
        caseId: caseId,
        documentId: documentId,
        isSample: isSample,
        suggested: suggested,
        hasChargeLines: hasChargeLines
      )
    case .review(let caseId, _, let isSample):
      ReviewScreen(model: model, caseId: caseId, isSample: isSample)
    case .results(let caseId, _, let isSample):
      ResultsScreen(model: model, caseId: caseId, isSample: isSample)
    case .letter(let pages, let returnTo):
      LetterScreen(
        model: model,
        caseId: {
          switch returnTo {
          case .results(let caseId, _, _), .review(let caseId, _, _), .caseHome(let caseId, _, _):
            return caseId
          default:
            return nil
          }
        }(),
        pages: pages
      ) {
        switch returnTo {
        case .capture:
          model.screen = .capture
        case .saved(let pages):
          model.screen = .saved(pages)
        case .caseHome(let caseId, let token, let isSample):
          model.screen = .caseHome(caseId: caseId, libraryToken: token, isSample: isSample)
        case .review(let caseId, let token, let isSample):
          model.screen = .review(caseId: caseId, libraryToken: token, isSample: isSample)
        case .results(let caseId, let token, let isSample):
          model.screen = .results(caseId: caseId, libraryToken: token, isSample: isSample)
        }
      }
    }
  }
}
