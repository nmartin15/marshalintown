import Foundation

public struct BundleFileEntry: Codable, Sendable, Equatable {
  public var json: JSONValue?
  public var text: String?
  public var base64: String?

  public init(json: JSONValue? = nil, text: String? = nil, base64: String? = nil) {
    self.json = json
    self.text = text
    self.base64 = base64
  }
}

public struct PlainBundle: Codable, Sendable, Equatable {
  public var marshalArchive: Int
  public var encryption: String
  public var files: [String: BundleFileEntry]

  public init(marshalArchive: Int = 1, encryption: String = "none", files: [String: BundleFileEntry]) {
    self.marshalArchive = marshalArchive
    self.encryption = encryption
    self.files = files
  }
}

public enum ArchiveBundle: Codable, Sendable, Equatable {
  case plain(PlainBundle)
  case sealed(SealedBundle)

  public var encryption: String {
    switch self {
    case .plain(let plain): return plain.encryption
    case .sealed(let sealed): return sealed.encryption
    }
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: DynamicCodingKey.self)
    let encryption = try container.decode(String.self, forKey: DynamicCodingKey("encryption"))
    if encryption == "none" {
      self = .plain(try PlainBundle(from: decoder))
    } else {
      self = .sealed(try SealedBundle(from: decoder))
    }
  }

  public func encode(to encoder: Encoder) throws {
    switch self {
    case .plain(let plain): try plain.encode(to: encoder)
    case .sealed(let sealed): try sealed.encode(to: encoder)
    }
  }
}

public func storeToPlainBundle(_ store: any ArchiveStore) async throws -> PlainBundle {
  let paths = try await store.list("")
  var files: [String: BundleFileEntry] = [:]
  for path in paths {
    guard let bytes = try await store.readBytes(path) else { continue }
    if path.hasSuffix(".json") {
      let value = try JSONDecoder().decode(JSONValue.self, from: bytes)
      files[path] = BundleFileEntry(json: value)
    } else if path.hasSuffix(".jsonl") {
      files[path] = BundleFileEntry(text: String(decoding: bytes, as: UTF8.self))
    } else {
      files[path] = BundleFileEntry(base64: bytesToBase64(bytes))
    }
  }
  return PlainBundle(files: files)
}

public func plainBundleToStore(_ bundle: PlainBundle, store: any ArchiveStore) async throws {
  guard bundle.marshalArchive == 1, bundle.encryption == "none" else {
    throw ArchiveError("This file is not a Marshal archive.")
  }
  for (path, entry) in bundle.files {
    if let base64 = entry.base64 {
      try await store.writeBytes(path, try base64ToBytes(base64))
    } else if let text = entry.text {
      try await store.writeBytes(path, Data(text.utf8))
    } else if let json = entry.json {
      let data = try StoreJSON.encoder.encode(json)
      try await store.writeBytes(path, data)
    }
  }
}

public func exportBundle(store: any ArchiveStore, passphrase: String? = nil) async throws -> ArchiveBundle {
  let plain = try await storeToPlainBundle(store)
  guard let passphrase, !passphrase.isEmpty else { return .plain(plain) }
  let encoder = JSONEncoder()
  let filesData = try encoder.encode(plain.files)
  guard let filesJSON = String(data: filesData, encoding: .utf8) else {
    throw ArchiveError("Could not export this archive.")
  }
  return .sealed(try sealString(filesJSON, passphrase: passphrase))
}

public func importBundle(_ bundle: ArchiveBundle, store: any ArchiveStore, passphrase: String? = nil) async throws {
  switch bundle {
  case .plain(let plain):
    try await plainBundleToStore(plain, store: store)
  case .sealed(let sealed):
    guard let passphrase, !passphrase.isEmpty else {
      throw ArchiveError("This archive is encrypted. Enter the passphrase.")
    }
    let filesJSON = try openSealedString(sealed, passphrase: passphrase)
    guard let filesData = filesJSON.data(using: .utf8) else {
      throw ArchiveError("This archive file is damaged.")
    }
    let files = try JSONDecoder().decode([String: BundleFileEntry].self, from: filesData)
    try await plainBundleToStore(PlainBundle(files: files), store: store)
  }
}

public func encodeArchiveBundle(_ bundle: ArchiveBundle) throws -> Data {
  try StoreJSON.encoder.encode(bundle)
}

public func decodeArchiveBundle(_ data: Data) throws -> ArchiveBundle {
  try StoreJSON.decoder.decode(ArchiveBundle.self, from: data)
}

private struct DynamicCodingKey: CodingKey {
  var stringValue: String
  var intValue: Int? { nil }

  init(_ string: String) { stringValue = string }
  init?(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { return nil }
}
