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

  func exportBundleFile(passphrase: String?) async throws -> URL {
    let library = try await ensureLibrary()
    let bundle = try await library.exportBundle(passphrase: passphrase)
    let data = try encodeArchiveBundle(bundle)
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("marshal-archive-\(UUID().uuidString.prefix(8)).json")
    try data.write(to: url, options: .atomic)
    return url
  }

  func importBundleFile(url: URL, passphrase: String?) async throws {
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
      if accessed { url.stopAccessingSecurityScopedResource() }
    }
    let data = try Data(contentsOf: url)
    let bundle = try decodeArchiveBundle(data)
    try await store.clearAll()
    try await importBundle(bundle, store: store, passphrase: passphrase)
    library = try await Library.open(store: store)
    refreshLastPhoto()
  }
}
