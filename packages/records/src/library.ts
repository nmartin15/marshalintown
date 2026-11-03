import { exportBundle, importBundle, type ArchiveBundle } from "./bundle.js";
import {
  actionPath,
  activityPath,
  assertionsPath,
  blobPath,
  casePath,
  casePrefix,
  correctionsPath,
  disclosuresPath,
  documentPath,
  extractionPath,
  jobsPath,
  lineId,
  manifestPath,
  pageBlobPath,
  pageRecordPath,
  profilePath,
  runPath,
  tokensPath,
} from "./paths.js";
import { deriveStatus, resolveLines } from "./project.js";
import type { ArchiveStore } from "./store.js";
import { readJson, sha256Hex, writeJson } from "./store.js";
import type {
  ActionKind,
  ActionRecord,
  ActivityEntry,
  AnalysisRun,
  AnalysisRunDraft,
  Assertion,
  CaseRecord,
  CaseView,
  Correction,
  CorrectionField,
  Disclosure,
  DocumentKind,
  DocumentRecord,
  Episode,
  ExtractionReader,
  ExtractionRecord,
  HeaderRead,
  HouseholdProfile,
  Job,
  Json,
  LineDraft,
  Manifest,
  OcrToken,
  PageRecord,
  PageRole,
  Totals,
} from "./types.js";
import { SCHEMA_VERSION } from "./types.js";

export class ArchiveError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "ArchiveError";
  }
}

export type LibraryOptions = {
  now?: () => string;
  id?: () => string;
};

const defaultProfile: HouseholdProfile = { coverage: "unknown" };

export class Library {
  private constructor(
    readonly store: ArchiveStore,
    private readonly now: () => string,
    private readonly id: () => string,
  ) {}

  static async create(store: ArchiveStore, options: LibraryOptions = {}): Promise<Library> {
    const library = new Library(store, options.now ?? isoNow, options.id ?? randomId);
    const manifest: Manifest = {
      schemaVersion: SCHEMA_VERSION,
      id: library.id(),
      createdAt: library.now(),
    };
    await writeJson(store, manifestPath, manifest);
    await writeJson(store, profilePath, defaultProfile);
    await library.activity("createLibrary", undefined, [manifest.id]);
    return library;
  }

  static async open(store: ArchiveStore, options: LibraryOptions = {}): Promise<Library> {
    const manifest = await readJson<Manifest>(store, manifestPath);
    if (!manifest) throw new ArchiveError("This folder has no Marshal archive.");
    if (manifest.schemaVersion !== SCHEMA_VERSION) {
      throw new ArchiveError(`Archive schema ${String(manifest.schemaVersion)} cannot be opened by this version.`);
    }
    return new Library(store, options.now ?? isoNow, options.id ?? randomId);
  }

  async setProfile(profile: HouseholdProfile): Promise<void> {
    await writeJson(this.store, profilePath, profile);
    await this.activity("setProfile");
  }

  async getProfile(): Promise<HouseholdProfile> {
    return (await readJson<HouseholdProfile>(this.store, profilePath)) ?? defaultProfile;
  }

  async addDocument(input: {
    caseId?: string;
    kind: DocumentKind;
    filename: string;
    mime: string;
    bytes: Uint8Array;
    episode?: Episode;
  }): Promise<{ caseId: string; document: DocumentRecord }> {
    const caseId = input.caseId ?? (await this.createCase(input.episode)).id;
    if (input.episode && input.caseId) await this.updateEpisode(caseId, input.episode);
    const existing = await readJson<CaseRecord>(this.store, casePath(caseId));
    if (!existing) throw new ArchiveError("That case is not in this archive.");

    const documentId = this.id();
    const storedBlobPath = blobPath(caseId, documentId);
    const document: DocumentRecord = {
      id: documentId,
      caseId,
      kind: input.kind,
      filename: input.filename,
      mime: input.mime,
      byteLength: input.bytes.byteLength,
      sha256: await sha256Hex(input.bytes),
      capturedAt: this.now(),
      blobPath: storedBlobPath,
    };
    await this.store.writeBytes(storedBlobPath, input.bytes);
    await writeJson(this.store, documentPath(caseId, documentId), document);
    await this.addJob(caseId, { kind: "store_document", status: "done", documentId });
    await this.addJob(caseId, { kind: "extract", status: "pending", documentId });
    await this.touchCase(caseId);
    await this.activity("addDocument", caseId, [documentId]);
    return { caseId, document };
  }

  async updateEpisode(caseId: string, episode: Episode): Promise<CaseRecord> {
    const record = await this.requireCase(caseId);
    record.episode = { ...record.episode, ...episode };
    record.updatedAt = this.now();
    await writeJson(this.store, casePath(caseId), record);
    await this.activity("updateEpisode", caseId);
    return record;
  }

  async addPage(input: {
    caseId: string;
    documentId: string;
    filename: string;
    mime: string;
    bytes: Uint8Array;
    role?: PageRole;
    width?: number;
    height?: number;
  }): Promise<PageRecord> {
    const document = await readJson<DocumentRecord>(this.store, documentPath(input.caseId, input.documentId));
    if (!document) throw new ArchiveError("That document is not in this case.");
    const stored = await this.storedPages(input.caseId, input.documentId);
    if (stored.length === 0) {
      await this.writePage(input.caseId, {
        id: this.id(),
        documentId: input.documentId,
        index: 1,
        role: "unknown",
        mime: document.mime,
        byteLength: document.byteLength,
        sha256: document.sha256,
        capturedAt: document.capturedAt,
        blobPath: document.blobPath,
      });
    }
    const pages = await this.storedPages(input.caseId, input.documentId);
    const nextIndex = pages.reduce((highest, page) => Math.max(highest, page.index), 0) + 1;
    const pageId = this.id();
    const storedBlob = pageBlobPath(input.caseId, pageId);
    await this.store.writeBytes(storedBlob, input.bytes);
    const page: PageRecord = {
      id: pageId,
      documentId: input.documentId,
      index: nextIndex,
      role: input.role ?? "unknown",
      mime: input.mime,
      byteLength: input.bytes.byteLength,
      sha256: await sha256Hex(input.bytes),
      capturedAt: this.now(),
      blobPath: storedBlob,
      width: input.width,
      height: input.height,
    };
    await this.writePage(input.caseId, page);
    await this.touchCase(input.caseId);
    await this.activity("addPage", input.caseId, [pageId]);
    return page;
  }

  async saveExtraction(input: {
    caseId: string;
    documentId: string;
    method: ExtractionRecord["method"];
    model?: string;
    reader?: ExtractionReader;
    header?: HeaderRead[];
    warnings?: string[];
    tokens?: OcrToken[];
    totals?: Totals;
    lines: LineDraft[];
  }): Promise<ExtractionRecord> {
    await this.requireCase(input.caseId);
    const document = await readJson<DocumentRecord>(this.store, documentPath(input.caseId, input.documentId));
    if (!document) throw new ArchiveError("That document is not in this case.");
    const extractionId = this.id();
    const tokenFile = input.tokens && input.tokens.length > 0 ? tokensPath(input.caseId, extractionId) : undefined;
    const extraction: ExtractionRecord = {
      id: extractionId,
      documentId: input.documentId,
      createdAt: this.now(),
      method: input.method,
      model: input.model,
      reader: input.reader,
      header: input.header,
      warnings: input.warnings,
      tokensPath: tokenFile,
      totals: input.totals,
      lines: input.lines.map((line) => ({
        ...line,
        id: lineId(input.documentId, line.lineNumber),
        documentId: input.documentId,
        extractionId,
      })),
    };
    if (tokenFile && input.tokens) await writeJson(this.store, tokenFile, input.tokens);
    await writeJson(this.store, extractionPath(input.caseId, extractionId), extraction);
    await this.addJob(input.caseId, { kind: "extract", status: "done", documentId: input.documentId });
    await this.touchCase(input.caseId);
    await this.activity("saveExtraction", input.caseId, [extractionId]);
    return extraction;
  }

  async readTokens(caseId: string, extractionId: string): Promise<OcrToken[]> {
    const extraction = await readJson<ExtractionRecord>(this.store, extractionPath(caseId, extractionId));
    if (!extraction?.tokensPath) return [];
    return (await readJson<OcrToken[]>(this.store, extraction.tokensPath)) ?? [];
  }

  async correctLine(caseId: string, lineIdValue: string, field: CorrectionField, value: Json): Promise<Correction> {
    await this.requireCase(caseId);
    const correction: Correction = { id: this.id(), lineId: lineIdValue, field, value, at: this.now() };
    const corrections = await this.readList<Correction>(correctionsPath(caseId));
    corrections.push(correction);
    await writeJson(this.store, correctionsPath(caseId), corrections);
    await this.activity("correctLine", caseId, [correction.id]);
    return correction;
  }

  async assertFact(caseId: string, key: string, value: Json): Promise<Assertion> {
    await this.requireCase(caseId);
    const assertion: Assertion = { id: this.id(), key, value, at: this.now() };
    const assertions = await this.readList<Assertion>(assertionsPath(caseId));
    assertions.push(assertion);
    await writeJson(this.store, assertionsPath(caseId), assertions);
    await this.activity("assertFact", caseId, [assertion.id]);
    return assertion;
  }

  async saveRun(caseId: string, draft: AnalysisRunDraft): Promise<AnalysisRun> {
    await this.requireCase(caseId);
    const run: AnalysisRun = { ...draft, id: this.id(), caseId, createdAt: this.now() };
    await writeJson(this.store, runPath(caseId, run.id), run);
    await this.addJob(caseId, { kind: "analyze", status: "done" });
    await this.touchCase(caseId);
    await this.activity("saveRun", caseId, [run.id]);
    return run;
  }

  async saveAction(caseId: string, kind: ActionKind, basedOnRunId: string, body: string): Promise<ActionRecord> {
    await this.requireCase(caseId);
    const run = await readJson<AnalysisRun>(this.store, runPath(caseId, basedOnRunId));
    if (!run) throw new ArchiveError("That analysis run is not in this case.");
    const now = this.now();
    const action: ActionRecord = {
      id: this.id(),
      caseId,
      kind,
      basedOnRunId,
      revision: 1,
      body,
      state: "draft",
      createdAt: now,
      updatedAt: now,
    };
    await writeJson(this.store, actionPath(caseId, action.id), action);
    await this.activity("saveAction", caseId, [action.id]);
    return action;
  }

  async reviseAction(caseId: string, actionId: string, body: string): Promise<ActionRecord> {
    const action = await this.requireAction(caseId, actionId);
    if (action.state === "sent") throw new ArchiveError("A letter that was marked sent cannot be changed.");
    action.body = body;
    action.revision += 1;
    action.state = "draft";
    action.updatedAt = this.now();
    await writeJson(this.store, actionPath(caseId, actionId), action);
    await this.activity("reviseAction", caseId, [actionId]);
    return action;
  }

  async markActionExported(caseId: string, actionId: string): Promise<ActionRecord> {
    const action = await this.requireAction(caseId, actionId);
    if (action.state === "sent") return action;
    action.state = "exported";
    action.updatedAt = this.now();
    await writeJson(this.store, actionPath(caseId, actionId), action);
    await this.activity("markActionExported", caseId, [actionId]);
    return action;
  }

  async markActionSent(caseId: string, actionId: string): Promise<ActionRecord> {
    const action = await this.requireAction(caseId, actionId);
    action.state = "sent";
    action.sentAt = this.now();
    action.updatedAt = action.sentAt;
    await writeJson(this.store, actionPath(caseId, actionId), action);
    await this.activity("markActionSent", caseId, [actionId]);
    return action;
  }

  async recordDisclosure(input: Omit<Disclosure, "id" | "at"> & { caseId: string }): Promise<Disclosure> {
    await this.requireCase(input.caseId);
    const disclosure: Disclosure = { ...input, id: this.id(), at: this.now() };
    const disclosures = await this.readList<Disclosure>(disclosuresPath(input.caseId));
    disclosures.push(disclosure);
    await writeJson(this.store, disclosuresPath(input.caseId), disclosures);
    await this.activity("recordDisclosure", input.caseId, [disclosure.id]);
    return disclosure;
  }

  async project(caseId: string): Promise<CaseView> {
    const record = await this.requireCase(caseId);
    const documents = await this.readRecords<DocumentRecord>(`${casePrefix(caseId)}documents/`);
    const pages = await this.pagesFor(caseId, documents);
    const extractions = await this.readRecords<ExtractionRecord>(`${casePrefix(caseId)}extractions/`);
    const corrections = await this.readList<Correction>(correctionsPath(caseId));
    const runs = (await this.readRecords<AnalysisRun>(`${casePrefix(caseId)}runs/`)).sort((left, right) =>
      left.createdAt.localeCompare(right.createdAt),
    );
    return {
      caseId,
      episode: record.episode,
      profile: await this.getProfile(),
      documents,
      pages,
      lines: resolveLines(extractions, corrections),
      extractions,
      assertions: await this.readList<Assertion>(assertionsPath(caseId)),
      runs,
      actions: await this.readRecords<ActionRecord>(`${casePrefix(caseId)}actions/`),
      jobs: await this.readList<Job>(jobsPath(caseId)),
      disclosures: await this.readList<Disclosure>(disclosuresPath(caseId)),
      status: deriveStatus(documents, extractions, runs.length),
    };
  }

  async listCaseIds(): Promise<string[]> {
    const paths = await this.store.list("cases/");
    const ids = new Set<string>();
    for (const filePath of paths) {
      const id = filePath.split("/")[1];
      if (id) ids.add(id);
    }
    return [...ids].sort();
  }

  async exportBundle(passphrase?: string): Promise<ArchiveBundle> {
    await this.activity("exportBundle");
    return exportBundle(this.store, passphrase);
  }

  async deleteCase(caseId: string): Promise<void> {
    const paths = await this.store.list(casePrefix(caseId));
    for (const filePath of paths) await this.store.delete(filePath);
    await this.activity("deleteCase", caseId);
  }

  async deleteLibrary(): Promise<void> {
    const paths = await this.store.list("");
    for (const filePath of paths) await this.store.delete(filePath);
  }

  private async createCase(episode: Episode = {}): Promise<CaseRecord> {
    const now = this.now();
    const record: CaseRecord = { id: this.id(), createdAt: now, updatedAt: now, episode };
    await writeJson(this.store, casePath(record.id), record);
    await writeJson(this.store, correctionsPath(record.id), []);
    await writeJson(this.store, assertionsPath(record.id), []);
    await writeJson(this.store, jobsPath(record.id), []);
    await writeJson(this.store, disclosuresPath(record.id), []);
    return record;
  }

  private async requireCase(caseId: string): Promise<CaseRecord> {
    const record = await readJson<CaseRecord>(this.store, casePath(caseId));
    if (!record) throw new ArchiveError("That case is not in this archive.");
    return record;
  }

  private async requireAction(caseId: string, actionId: string): Promise<ActionRecord> {
    const action = await readJson<ActionRecord>(this.store, actionPath(caseId, actionId));
    if (!action) throw new ArchiveError("That letter is not in this case.");
    return action;
  }

  private async touchCase(caseId: string): Promise<void> {
    const record = await this.requireCase(caseId);
    record.updatedAt = this.now();
    await writeJson(this.store, casePath(caseId), record);
  }

  private async addJob(caseId: string, job: Omit<Job, "id" | "updatedAt">): Promise<void> {
    const jobs = await this.readList<Job>(jobsPath(caseId));
    if (job.kind === "extract" && job.documentId) {
      const pending = jobs.find((item) => item.kind === "extract" && item.documentId === job.documentId && item.status === "pending");
      if (pending && job.status === "done") {
        pending.status = "done";
        pending.updatedAt = this.now();
        await writeJson(this.store, jobsPath(caseId), jobs);
        return;
      }
    }
    jobs.push({ ...job, id: this.id(), updatedAt: this.now() });
    await writeJson(this.store, jobsPath(caseId), jobs);
  }

  private async pagesFor(caseId: string, documents: DocumentRecord[]): Promise<PageRecord[]> {
    const stored = await this.readRecords<PageRecord>(`${casePrefix(caseId)}pages/`);
    const pages: PageRecord[] = [];
    for (const document of documents) {
      const own = stored.filter((page) => page.documentId === document.id).sort((left, right) => left.index - right.index);
      if (own.length > 0) {
        pages.push(...own);
        continue;
      }
      pages.push({
        id: `${document.id}:page1`,
        documentId: document.id,
        index: 1,
        role: "unknown",
        mime: document.mime,
        byteLength: document.byteLength,
        sha256: document.sha256,
        capturedAt: document.capturedAt,
        blobPath: document.blobPath,
      });
    }
    return pages;
  }

  private async storedPages(caseId: string, documentId: string): Promise<PageRecord[]> {
    const stored = await this.readRecords<PageRecord>(`${casePrefix(caseId)}pages/`);
    return stored.filter((page) => page.documentId === documentId);
  }

  private async writePage(caseId: string, page: PageRecord): Promise<void> {
    await writeJson(this.store, pageRecordPath(caseId, page.id), page);
  }

  private async readList<T>(path: string): Promise<T[]> {
    return (await readJson<T[]>(this.store, path)) ?? [];
  }

  private async readRecords<T>(prefix: string): Promise<T[]> {
    const paths = (await this.store.list(prefix)).filter((filePath) => filePath.endsWith(".json"));
    const records: T[] = [];
    for (const filePath of paths) {
      const record = await readJson<T>(this.store, filePath);
      if (record) records.push(record);
    }
    return records;
  }

  private async activity(command: string, caseId?: string, ids?: string[]): Promise<void> {
    const entry: ActivityEntry = { at: this.now(), command, caseId, ids };
    const current = await this.store.readBytes(activityPath);
    const line = JSON.stringify(entry) + "\n";
    const next = new TextEncoder().encode(line);
    if (!current) {
      await this.store.writeBytes(activityPath, next);
      return;
    }
    const combined = new Uint8Array(current.length + next.length);
    combined.set(current, 0);
    combined.set(next, current.length);
    await this.store.writeBytes(activityPath, combined);
  }
}

export async function importLibrary(
  bundle: ArchiveBundle,
  store: ArchiveStore,
  passphrase?: string,
  options: LibraryOptions = {},
): Promise<Library> {
  await importBundle(bundle, store, passphrase);
  return Library.open(store, options);
}

function isoNow(): string {
  return new Date().toISOString();
}

function randomId(): string {
  return crypto.randomUUID();
}
