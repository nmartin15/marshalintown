import { mkdir, readdir, readFile, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import type { ArchiveStore } from "./store.js";

export class FileStore implements ArchiveStore {
  constructor(readonly root: string) {}

  private full(relativePath: string): string {
    const resolved = path.resolve(this.root, relativePath);
    const root = path.resolve(this.root);
    if (resolved !== root && !resolved.startsWith(root + path.sep)) {
      throw new Error("Archive path escapes the library folder.");
    }
    return resolved;
  }

  async readBytes(relativePath: string): Promise<Uint8Array | undefined> {
    try {
      return new Uint8Array(await readFile(this.full(relativePath)));
    } catch (error) {
      if (isMissing(error)) return undefined;
      throw error;
    }
  }

  async writeBytes(relativePath: string, bytes: Uint8Array): Promise<void> {
    const full = this.full(relativePath);
    await mkdir(path.dirname(full), { recursive: true });
    await writeFile(full, bytes);
  }

  async list(prefix: string): Promise<string[]> {
    const found: string[] = [];
    await walk(this.root, "", found);
    return found.filter((item) => item.startsWith(prefix)).sort();
  }

  async delete(relativePath: string): Promise<void> {
    await rm(this.full(relativePath), { force: true });
  }
}

async function walk(root: string, relative: string, found: string[]): Promise<void> {
  let entries;
  try {
    entries = await readdir(path.join(root, relative), { withFileTypes: true });
  } catch (error) {
    if (isMissing(error)) return;
    throw error;
  }
  for (const entry of entries) {
    const next = relative ? path.posix.join(relative.split(path.sep).join("/"), entry.name) : entry.name;
    if (entry.isDirectory()) await walk(root, path.join(relative, entry.name), found);
    else found.push(next.split(path.sep).join("/"));
  }
}

function isMissing(error: unknown): boolean {
  return typeof error === "object" && error !== null && "code" in error && error.code === "ENOENT";
}
