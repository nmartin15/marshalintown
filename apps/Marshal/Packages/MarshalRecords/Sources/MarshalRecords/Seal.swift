import CommonCrypto
import CryptoKit
import Foundation
import Security

public let bundleSealIterations = 210_000

public struct SealedBundle: Codable, Sendable, Equatable {
  public var marshalArchive: Int
  public var encryption: String
  public var kdf: String
  public var iterations: Int
  public var salt: String
  public var iv: String
  public var ciphertext: String

  public init(
    marshalArchive: Int = 1,
    encryption: String = "passphrase-aes-gcm-v1",
    kdf: String = "PBKDF2-SHA-256",
    iterations: Int,
    salt: String,
    iv: String,
    ciphertext: String
  ) {
    self.marshalArchive = marshalArchive
    self.encryption = encryption
    self.kdf = kdf
    self.iterations = iterations
    self.salt = salt
    self.iv = iv
    self.ciphertext = ciphertext
  }
}

public func sealString(_ plain: String, passphrase: String) throws -> SealedBundle {
  var salt = Data(count: 16)
  var iv = Data(count: 12)
  salt.withUnsafeMutableBytes { _ = SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
  iv.withUnsafeMutableBytes { _ = SecRandomCopyBytes(kSecRandomDefault, 12, $0.baseAddress!) }
  let key = try deriveKey(passphrase: passphrase, salt: salt, iterations: bundleSealIterations)
  let sealed = try AES.GCM.seal(Data(plain.utf8), using: key, nonce: AES.GCM.Nonce(data: iv))
  // Store iv separately and ciphertext||tag, matching the TypeScript WebCrypto exporter.
  let ciphertext = sealed.ciphertext + sealed.tag
  return SealedBundle(
    iterations: bundleSealIterations,
    salt: bytesToBase64(salt),
    iv: bytesToBase64(iv),
    ciphertext: bytesToBase64(ciphertext)
  )
}

public func openSealedString(_ sealed: SealedBundle, passphrase: String) throws -> String {
  guard sealed.encryption == "passphrase-aes-gcm-v1", sealed.kdf == "PBKDF2-SHA-256" else {
    throw ArchiveError("This archive uses an encryption method this version cannot open.")
  }
  let salt = try base64ToBytes(sealed.salt)
  let iv = try base64ToBytes(sealed.iv)
  let blob = try base64ToBytes(sealed.ciphertext)
  guard blob.count > 16 else {
    throw ArchiveError("The passphrase did not open this archive.")
  }
  let ciphertext = blob.prefix(blob.count - 16)
  let tag = blob.suffix(16)
  let key = try deriveKey(passphrase: passphrase, salt: salt, iterations: sealed.iterations)
  do {
    let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: ciphertext, tag: tag)
    let plain = try AES.GCM.open(box, using: key)
    guard let text = String(data: plain, encoding: .utf8) else {
      throw ArchiveError("The passphrase did not open this archive.")
    }
    return text
  } catch {
    throw ArchiveError("The passphrase did not open this archive.")
  }
}

public func bytesToBase64(_ data: Data) -> String {
  data.base64EncodedString()
}

public func base64ToBytes(_ value: String) throws -> Data {
  guard let data = Data(base64Encoded: value) else {
    throw ArchiveError("This archive file is damaged.")
  }
  return data
}

private func deriveKey(passphrase: String, salt: Data, iterations: Int) throws -> SymmetricKey {
  let password = Array(passphrase.utf8)
  var derived = Data(count: 32)
  let status = derived.withUnsafeMutableBytes { derivedBytes in
    salt.withUnsafeBytes { saltBytes in
      CCKeyDerivationPBKDF(
        CCPBKDFAlgorithm(kCCPBKDF2),
        password,
        password.count,
        saltBytes.bindMemory(to: UInt8.self).baseAddress,
        salt.count,
        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
        UInt32(iterations),
        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
        32
      )
    }
  }
  guard status == kCCSuccess else {
    throw ArchiveError("Could not derive an archive key.")
  }
  return SymmetricKey(data: derived)
}
