import { base64ToBytes, bytesToBase64 } from "./store.js";

const ITERATIONS = 210_000;
const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

export type SealedBundle = {
  marshalArchive: 1;
  encryption: "passphrase-aes-gcm-v1";
  kdf: "PBKDF2-SHA-256";
  iterations: number;
  salt: string;
  iv: string;
  ciphertext: string;
};

export async function sealString(plain: string, passphrase: string): Promise<SealedBundle> {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const key = await deriveKey(passphrase, salt);
  const ciphertext = new Uint8Array(
    await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, textEncoder.encode(plain)),
  );
  return {
    marshalArchive: 1,
    encryption: "passphrase-aes-gcm-v1",
    kdf: "PBKDF2-SHA-256",
    iterations: ITERATIONS,
    salt: bytesToBase64(salt),
    iv: bytesToBase64(iv),
    ciphertext: bytesToBase64(ciphertext),
  };
}

export async function openSealedString(sealed: SealedBundle, passphrase: string): Promise<string> {
  if (sealed.encryption !== "passphrase-aes-gcm-v1" || sealed.kdf !== "PBKDF2-SHA-256") {
    throw new Error("This archive uses an encryption method this version cannot open.");
  }
  const salt = base64ToBytes(sealed.salt);
  const iv = base64ToBytes(sealed.iv);
  const key = await deriveKey(passphrase, salt, sealed.iterations);
  const ciphertext = base64ToBytes(sealed.ciphertext);
  try {
    const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: copyBuffer(iv) }, key, copyBuffer(ciphertext));
    return textDecoder.decode(plain);
  } catch {
    throw new Error("The passphrase did not open this archive.");
  }
}

function copyBuffer(bytes: Uint8Array): ArrayBuffer {
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
}

async function deriveKey(passphrase: string, salt: Uint8Array, iterations = ITERATIONS): Promise<CryptoKey> {
  const material = await crypto.subtle.importKey("raw", textEncoder.encode(passphrase), "PBKDF2", false, [
    "deriveKey",
  ]);
  return crypto.subtle.deriveKey(
    {
      name: "PBKDF2",
      hash: "SHA-256",
      salt: copyBuffer(salt),
      iterations,
    },
    material,
    { name: "AES-GCM", length: 256 },
    false,
    ["encrypt", "decrypt"],
  );
}
