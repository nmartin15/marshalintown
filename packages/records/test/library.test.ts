import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { FileStore } from "../src/fs-store.js";
import { importLibrary, Library } from "../src/library.js";
import { MemoryStore } from "../src/memory-store.js";

const encoder = new TextEncoder();

function clock(start = "2026-04-01T00:00:00.000Z") {
  let tick = 0;
  return () => {
    tick += 1;
    return start.replace("00.000Z", String(tick).padStart(2, "0") + ".000Z");
  };
}

function ids() {
  let tick = 0;
  return () => `id-${++tick}`;
}

function library() {
  return Library.create(new MemoryStore(), { now: clock(), id: ids() });
}

describe("archive", () => {
  it("keeps a correction across a second extraction of the same line number", async () => {
    const archive = await library();
    const { caseId, document } = await archive.addDocument({
      kind: "itemized_bill",
      filename: "bill.txt",
      mime: "text/plain",
      bytes: encoder.encode("bill"),
      episode: { providerName: "Northwater Hospital" },
    });
    await archive.saveExtraction({
      caseId,
      documentId: document.id,
      method: "text",
      lines: [{ lineNumber: 1, descriptionFromBill: "Visit", billedCents: 1000, confidence: "high" }],
    });
    await archive.correctLine(caseId, `${document.id}:L1`, "billedCents", 2500);
    await archive.saveExtraction({
      caseId,
      documentId: document.id,
      method: "text",
      lines: [{ lineNumber: 1, descriptionFromBill: "Visit", billedCents: 1000, confidence: "high" }],
    });

    const view = await archive.project(caseId);
    expect(view.extractions).toHaveLength(2);
    expect(view.lines[0]?.billedCents).toBe(2500);
    expect(view.lines[0]?.correctedFields).toEqual(["billedCents"]);
    expect(view.status).toBe("ready_to_analyze");
  });

  it("freezes a sent letter and keeps the original document after export", async () => {
    const archive = await library();
    const bytes = encoder.encode("original-photo");
    const { caseId, document } = await archive.addDocument({
      kind: "summary_bill",
      filename: "page.jpg",
      mime: "image/jpeg",
      bytes,
    });
    const run = await archive.saveRun(caseId, emptyRun());
    const action = await archive.saveAction(caseId, "request_itemized_bill", run.id, "Please send an itemized bill.");
    await archive.reviseAction(caseId, action.id, "Please send every line.");
    await archive.markActionSent(caseId, action.id);
    await expect(archive.reviseAction(caseId, action.id, "changed")).rejects.toThrow(/marked sent/);

    const exported = await archive.exportBundle();
    const opened = await importLibrary(exported, new MemoryStore(), undefined, { now: clock(), id: ids() });
    const view = await opened.project(caseId);
    expect(view.actions[0]?.body).toBe("Please send every line.");
    expect(view.actions[0]?.state).toBe("sent");
    const stored = await opened.store.readBytes(document.blobPath);
    expect(new TextDecoder().decode(stored)).toBe("original-photo");
  });

  it("round-trips an encrypted export and rejects the wrong passphrase", async () => {
    const archive = await library();
    const { caseId } = await archive.addDocument({
      kind: "itemized_bill",
      filename: "bill.txt",
      mime: "text/plain",
      bytes: encoder.encode("secret-bill"),
      episode: { providerName: "Northwater Hospital" },
    });
    const sealed = await archive.exportBundle("correct horse");
    expect(sealed.encryption).toBe("passphrase-aes-gcm-v1");
    await expect(importLibrary(sealed, new MemoryStore(), "wrong")).rejects.toThrow(/passphrase/);
    const opened = await importLibrary(sealed, new MemoryStore(), "correct horse");
    const view = await opened.project(caseId);
    expect(view.episode.providerName).toBe("Northwater Hospital");
    expect(view.documents[0]?.byteLength).toBe("secret-bill".length);
  });

  it("drops a deleted case and keeps document text out of the activity log", async () => {
    const archive = await library();
    const { caseId } = await archive.addDocument({
      kind: "itemized_bill",
      filename: "bill.txt",
      mime: "text/plain",
      bytes: encoder.encode("patient line 99213 billed 50000"),
    });
    await archive.deleteCase(caseId);
    expect(await archive.listCaseIds()).toEqual([]);
    const log = new TextDecoder().decode(await archive.store.readBytes("activity.jsonl"));
    expect(log).toContain("addDocument");
    expect(log).not.toContain("99213");
    expect(log).not.toContain("50000");
  });

  it("keeps ordered pages and the raw number each charge was read from", async () => {
    const archive = await library();
    const { caseId, document } = await archive.addDocument({
      kind: "itemized_bill",
      filename: "page-1.jpg",
      mime: "image/jpeg",
      bytes: encoder.encode("summary-page"),
    });
    const first = await archive.project(caseId);
    expect(first.pages.map((page) => page.index)).toEqual([1]);
    expect(first.pages[0]?.blobPath).toBe(document.blobPath);

    await archive.addPage({
      caseId,
      documentId: document.id,
      filename: "page-2.jpg",
      mime: "image/jpeg",
      bytes: encoder.encode("itemized-page"),
      role: "itemized",
    });
    const extraction = await archive.saveExtraction({
      caseId,
      documentId: document.id,
      method: "vision",
      reader: { vendor: "layout-ocr", model: "tables" },
      header: [{ field: "totalBilled", raw: "$3,010.00", value: 301000, confidence: "high" }],
      warnings: ["Page 2 has a tight money column."],
      tokens: [
        {
          pageIndex: 2,
          text: "1,250.00",
          confidence: 0.42,
          box: { pageIndex: 2, x: 0.7, y: 0.4, width: 0.12, height: 0.02 },
        },
      ],
      lines: [
        {
          lineNumber: 1,
          descriptionFromBill: "CT scan",
          billedCents: 125000,
          confidence: "medium",
          reads: [
            {
              field: "billedCents",
              raw: "1,250.00",
              confidence: "low",
              box: { pageIndex: 2, x: 0.7, y: 0.4, width: 0.12, height: 0.02 },
            },
          ],
        },
      ],
    });

    const view = await archive.project(caseId);
    expect(view.pages.map((page) => page.index)).toEqual([1, 2]);
    expect(view.pages[1]?.role).toBe("itemized");
    const second = await archive.store.readBytes(view.pages[1]!.blobPath);
    expect(new TextDecoder().decode(second)).toBe("itemized-page");
    expect(view.lines[0]?.reads?.[0]?.raw).toBe("1,250.00");
    expect(view.extractions[0]?.header?.[0]?.raw).toBe("$3,010.00");
    expect(await archive.readTokens(caseId, extraction.id)).toHaveLength(1);

    const log = new TextDecoder().decode(await archive.store.readBytes("activity.jsonl"));
    expect(log).toContain("addPage");
    expect(log).not.toContain("1,250.00");
    expect(log).not.toContain("itemized-page");
  });

  it("refuses a newer schema", async () => {
    const store = new MemoryStore();
    await store.writeBytes(
      "manifest.json",
      new TextEncoder().encode(JSON.stringify({ schemaVersion: 99, id: "x", createdAt: "2026-01-01T00:00:00.000Z" })),
    );
    await expect(Library.open(store)).rejects.toThrow(/schema 99/);
  });
});

describe("file store", () => {
  const folders: string[] = [];
  afterEach(async () => {
    await Promise.all(folders.splice(0).map((folder) => rm(folder, { recursive: true, force: true })));
  });

  it("writes and reads a case on disk", async () => {
    const folder = await mkdtemp(path.join(tmpdir(), "marshal-"));
    folders.push(folder);
    const archive = await Library.create(new FileStore(folder), { now: clock(), id: ids() });
    const { caseId } = await archive.addDocument({
      kind: "eob",
      filename: "eob.txt",
      mime: "text/plain",
      bytes: encoder.encode("eob"),
    });
    const reopened = await Library.open(new FileStore(folder), { now: clock(), id: ids() });
    expect((await reopened.project(caseId)).documents).toHaveLength(1);
  });
});

function emptyRun() {
  return {
    analyzerVersions: [],
    findings: [],
    benchmarks: [],
    protections: [],
    deadlines: [],
    blocked: [],
    summary: { possibleErrorCents: 0 },
  };
}
