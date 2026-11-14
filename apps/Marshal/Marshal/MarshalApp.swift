import SwiftUI
import UIKit

@main
struct MarshalApp: App {
  @StateObject private var model = AppModel()

  var body: some Scene {
    WindowGroup {
      RootView(model: model)
        .task { await model.bootstrap() }
        .fullScreenCover(isPresented: $model.showCamera) {
          CameraPicker(
            source: UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary,
            onImage: { image in
              model.showCamera = false
              guard let data = image.jpegData(compressionQuality: 0.9) else { return }
              let photo = CapturedPhoto(data: data, preview: image)
              if case .saved(let pages) = model.screen, !pages.documentId.isEmpty {
                model.screen = .preview(photo, append: pages)
              } else {
                model.screen = .preview(photo, append: nil)
              }
            },
            onCancel: { model.showCamera = false }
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
    }
  }

  @ViewBuilder
  private var content: some View {
    switch model.screen {
    case .capture:
      CaptureScreen(model: model)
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
    case .saved(let pages):
      SavedScreen(
        pages: pages,
        canAdd: !pages.documentId.isEmpty,
        onAdd: { model.showCamera = true },
        onLetter: {
          Task { await model.finishBill(pages) }
        },
        onHome: { model.screen = .capture }
      )
    case .reading:
      ReadingScreen()
    case .results(let caseId, _, let isSample):
      ResultsScreen(model: model, caseId: caseId, isSample: isSample)
    case .letter(let pages, let returnTo):
      LetterScreen(pages: pages) {
        switch returnTo {
        case .capture:
          model.screen = .capture
        case .saved(let pages):
          model.screen = .saved(pages)
        case .results(let caseId, let token, let isSample):
          model.screen = .results(caseId: caseId, libraryToken: token, isSample: isSample)
        }
      }
    }
  }
}
