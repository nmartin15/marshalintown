import type { ArchiveStore } from "./store.js";

export class MemoryStore implements ArchiveStore {
  readonly files = new Map<string, Uint8Array>();

  async readBytes(path: string): Promise<Uint8Array | undefined> {
    const bytes = this.files.get(path);
    return bytes ? new Uint8Array(bytes) : undefined;
  }

  async writeBytes(path: string, bytes: Uint8Array): Promise<void> {
    this.files.set(path, new Uint8Array(bytes));
  }

  async list(prefix: string): Promise<string[]> {
    return [...this.files.keys()].filter((path) => path.startsWith(prefix)).sort();
  }

  async delete(path: string): Promise<void> {
    this.files.delete(path);
  }
}
