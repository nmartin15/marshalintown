import type { ArchiveStore } from "./store.js";
import { base64ToBytes, bytesToBase64, readJson } from "./store.js";
import { openSealedString, sealString, type SealedBundle } from "./seal.js";

export type PlainBundle = {
  marshalArchive: 1;
  encryption: "none";
  files: Record<string, { json?: unknown; text?: string; base64?: string }>;
};

export type ArchiveBundle = PlainBundle | SealedBundle;

export async function storeToPlainBundle(store: ArchiveStore): Promise<PlainBundle> {
  const paths = await store.list("");
  const files: PlainBundle["files"] = {};
  for (const filePath of paths) {
    const bytes = await store.readBytes(filePath);
    if (!bytes) continue;
    if (filePath.endsWith(".json")) {
      files[filePath] = { json: JSON.parse(new TextDecoder().decode(bytes)) };
    } else if (filePath.endsWith(".jsonl")) {
      files[filePath] = { text: new TextDecoder().decode(bytes) };
    } else {
      files[filePath] = { base64: bytesToBase64(bytes) };
    }
  }
  return { marshalArchive: 1, encryption: "none", files };
}

export async function plainBundleToStore(bundle: PlainBundle, store: ArchiveStore): Promise<void> {
  if (bundle.marshalArchive !== 1 || bundle.encryption !== "none" || !bundle.files) {
    throw new Error("This file is not a Marshal archive.");
  }
  for (const [filePath, entry] of Object.entries(bundle.files)) {
    if (entry.base64) await store.writeBytes(filePath, base64ToBytes(entry.base64));
    else if (typeof entry.text === "string") await store.writeBytes(filePath, new TextEncoder().encode(entry.text));
    else await store.writeBytes(filePath, new TextEncoder().encode(JSON.stringify(entry.json, null, 2)));
  }
}

export async function exportBundle(store: ArchiveStore, passphrase?: string): Promise<ArchiveBundle> {
  const plain = await storeToPlainBundle(store);
  if (!passphrase) return plain;
  const sealed = await sealString(JSON.stringify(plain.files), passphrase);
  return sealed;
}

export async function importBundle(bundle: ArchiveBundle, store: ArchiveStore, passphrase?: string): Promise<void> {
  if (bundle.encryption === "none") {
    await plainBundleToStore(bundle, store);
    return;
  }
  if (!passphrase) throw new Error("This archive is encrypted. Enter the passphrase.");
  const files = JSON.parse(await openSealedString(bundle, passphrase)) as PlainBundle["files"];
  await plainBundleToStore({ marshalArchive: 1, encryption: "none", files }, store);
}

export async function readManifestVersion(store: ArchiveStore): Promise<number | undefined> {
  const manifest = await readJson<{ schemaVersion?: number }>(store, "manifest.json");
  return manifest?.schemaVersion;
}
