import CryptoKit
import Foundation

public protocol ArchiveStore: Sendable {
  func readBytes(_ path: String) async throws -> Data?
  func writeBytes(_ path: String, _ bytes: Data) async throws
  func list(_ prefix: String) async throws -> [String]
  func delete(_ path: String) async throws
}

public extension ArchiveStore {
  func clearAll() async throws {
    for path in try await list("") {
      try await delete(path)
    }
  }
}

public actor MemoryStore: ArchiveStore {
  private var files: [String: Data] = [:]

  public init() {}

  public func readBytes(_ path: String) async throws -> Data? {
    files[path]
  }

  public func writeBytes(_ path: String, _ bytes: Data) async throws {
    files[path] = bytes
  }

  public func list(_ prefix: String) async throws -> [String] {
    files.keys.filter { $0.hasPrefix(prefix) }.sorted()
  }

  public func delete(_ path: String) async throws {
    files.removeValue(forKey: path)
  }
}

public actor FileStore: ArchiveStore {
  private let root: URL

  public init(root: URL) throws {
    self.root = root
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  public static func applicationSupport(subdir: String = "MarshalArchive") throws -> FileStore {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    return try FileStore(root: base.appendingPathComponent(subdir, isDirectory: true))
  }

  public func readBytes(_ path: String) async throws -> Data? {
    let url = root.appendingPathComponent(path)
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    return try Data(contentsOf: url)
  }

  public func writeBytes(_ path: String, _ bytes: Data) async throws {
    let url = root.appendingPathComponent(path)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try bytes.write(to: url, options: .atomic)
  }

  public func list(_ prefix: String) async throws -> [String] {
    guard FileManager.default.fileExists(atPath: root.path) else { return [] }
    let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
    var paths: [String] = []
    while let item = enumerator?.nextObject() as? URL {
      let relative = item.path.replacingOccurrences(of: root.path + "/", with: "")
      if relative.hasPrefix(prefix), !relative.hasSuffix("/") {
        paths.append(relative)
      }
    }
    return paths.sorted()
  }

  public func delete(_ path: String) async throws {
    let url = root.appendingPathComponent(path)
    if FileManager.default.fileExists(atPath: url.path) {
      try FileManager.default.removeItem(at: url)
    }
  }
}

enum StoreJSON {
  static let encoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return encoder
  }()

  static let decoder = JSONDecoder()

  static func read<T: Decodable>(_ store: any ArchiveStore, _ path: String) async throws -> T? {
    guard let data = try await store.readBytes(path) else { return nil }
    return try decoder.decode(T.self, from: data)
  }

  static func write(_ store: any ArchiveStore, _ path: String, _ value: some Encodable) async throws {
    let data = try encoder.encode(value)
    try await store.writeBytes(path, data)
  }
}

public func sha256Hex(_ data: Data) -> String {
  SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
