import Foundation
import MarshalRecords
import SwiftUI

@MainActor
final class ArchiveSession: ObservableObject {
  @Published private(set) var library: Library?
  @Published var lastPhotoURL: URL?

  private let store: FileStore
  private let photoDir: URL

  init() {
    do {
      store = try FileStore.applicationSupport(subdir: "MarshalArchive")
      let support = try FileManager.default.url(
        for: .applicationSupportDirectory,
        in: .userDomainMask,
        appropriateFor: nil,
        create: true
      )
      photoDir = support.appendingPathComponent("MarshalPhotos", isDirectory: true)
      try FileManager.default.createDirectory(at: photoDir, withIntermediateDirectories: true)
    } catch {
      fatalError("Could not open Marshal storage: \(error)")
    }
  }

  func loadOrCreate() async {
    do {
      if try await store.readBytes("manifest.json") != nil {
        library = try await Library.open(store: store)
      } else {
        library = try await Library.create(store: store)
      }
      refreshLastPhoto()
    } catch {
      library = try? await Library.create(store: store)
    }
  }

  func ensureLibrary() async throws -> Library {
    if let library { return library }
    let created = try await Library.create(store: store)
    library = created
    return created
  }

  func savePhotoPreview(_ data: Data) throws -> URL {
    let url = photoDir.appendingPathComponent("last.jpg")
    try data.write(to: url, options: .atomic)
    lastPhotoURL = url
    return url
  }

  func refreshLastPhoto() {
    let url = photoDir.appendingPathComponent("last.jpg")
    lastPhotoURL = FileManager.default.fileExists(atPath: url.path) ? url : nil
  }
}
