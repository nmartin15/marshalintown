import { importLibrary, Library, MemoryStore, type ArchiveBundle, type DocumentRecord } from "@marshal/records";

const DB_NAME = "marshal";
const STORE = "archive";
const KEY = "bundle";

export async function loadLibrary(): Promise<Library | undefined> {
  const bundle = await readBundle();
  if (!bundle) return undefined;
  return importLibrary(bundle, new MemoryStore());
}

export async function saveLibrary(library: Library): Promise<void> {
  await writeBundle(await library.exportBundle());
}

export async function latestPhoto(library?: Library): Promise<{ url: string; document: DocumentRecord } | undefined> {
  const opened = library ?? (await loadLibrary());
  if (!opened) return undefined;
  const caseId = (await opened.listCaseIds()).at(-1);
  if (!caseId) return undefined;
  const view = await opened.project(caseId);
  const document = [...view.documents].reverse().find((item) => item.mime.startsWith("image/"));
  if (!document) return undefined;
  const bytes = await opened.store.readBytes(document.blobPath);
  if (!bytes) return undefined;
  const copy = new Uint8Array(bytes.byteLength);
  copy.set(bytes);
  return { url: URL.createObjectURL(new Blob([copy], { type: document.mime })), document };
}

function database(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 1);
    request.onupgradeneeded = () => {
      request.result.createObjectStore(STORE);
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

async function readBundle(): Promise<ArchiveBundle | undefined> {
  if (typeof indexedDB === "undefined") return undefined;
  const db = await database();
  return new Promise((resolve, reject) => {
    const request = db.transaction(STORE).objectStore(STORE).get(KEY);
    request.onsuccess = () => resolve(request.result as ArchiveBundle | undefined);
    request.onerror = () => reject(request.error);
  });
}

async function writeBundle(bundle: ArchiveBundle): Promise<void> {
  if (typeof indexedDB === "undefined") return;
  const db = await database();
  await new Promise<void>((resolve, reject) => {
    const request = db.transaction(STORE, "readwrite").objectStore(STORE).put(bundle, KEY);
    request.onsuccess = () => resolve();
    request.onerror = () => reject(request.error);
  });
}
