export interface ArchiveStore {
  readBytes(path: string): Promise<Uint8Array | undefined>;
  writeBytes(path: string, bytes: Uint8Array): Promise<void>;
  list(prefix: string): Promise<string[]>;
  delete(path: string): Promise<void>;
}

const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

export async function readJson<T>(store: ArchiveStore, path: string): Promise<T | undefined> {
  const bytes = await store.readBytes(path);
  if (!bytes) return undefined;
  return JSON.parse(textDecoder.decode(bytes)) as T;
}

export async function writeJson(store: ArchiveStore, path: string, value: unknown): Promise<void> {
  await store.writeBytes(path, textEncoder.encode(JSON.stringify(value, null, 2)));
}

export function bytesToBase64(bytes: Uint8Array): string {
  let binary = "";
  const size = 0x8000;
  for (let index = 0; index < bytes.length; index += size) {
    binary += String.fromCharCode(...bytes.subarray(index, index + size));
  }
  return btoa(binary);
}

export function base64ToBytes(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1) {
    bytes[index] = binary.charCodeAt(index);
  }
  return bytes;
}

export async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer);
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}
