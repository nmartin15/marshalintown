import Foundation

public final class Library: @unchecked Sendable {
  public let store: any ArchiveStore
  private let now: @Sendable () -> String
  private let id: @Sendable () -> String

  private init(
    store: any ArchiveStore,
    now: @escaping @Sendable () -> String,
    id: @escaping @Sendable () -> String
  ) {
    self.store = store
    self.now = now
    self.id = id
  }

  public static func create(
    store: any ArchiveStore,
    now: (@Sendable () -> String)? = nil,
    id: (@Sendable () -> String)? = nil
  ) async throws -> Library {
    let library = Library(
      store: store,
      now: now ?? { ISO8601DateFormatter().string(from: Date()) },
      id: id ?? { UUID().uuidString.lowercased() }
    )
    let manifest = Manifest(
      schemaVersion: schemaVersion,
      id: library.id(),
      createdAt: library.now()
    )
    try await StoreJSON.write(store, ArchivePaths.manifest, manifest)
    try await StoreJSON.write(store, ArchivePaths.profile, HouseholdProfile(coverage: .unknown))
    try await library.activity("createLibrary", caseId: nil, ids: [manifest.id])
    return library
  }

  public static func open(
    store: any ArchiveStore,
    now: (@Sendable () -> String)? = nil,
    id: (@Sendable () -> String)? = nil
  ) async throws -> Library {
    guard let manifest: Manifest = try await StoreJSON.read(store, ArchivePaths.manifest) else {
      throw ArchiveError("This folder has no Marshal archive.")
    }
    guard manifest.schemaVersion == schemaVersion else {
      throw ArchiveError("Archive schema \(manifest.schemaVersion) cannot be opened by this version.")
    }
    return Library(
      store: store,
      now: now ?? { ISO8601DateFormatter().string(from: Date()) },
      id: id ?? { UUID().uuidString.lowercased() }
    )
  }

  public func setProfile(_ profile: HouseholdProfile) async throws {
    try await StoreJSON.write(store, ArchivePaths.profile, profile)
    try await activity("setProfile")
  }

  public func getProfile() async throws -> HouseholdProfile {
    try await StoreJSON.read(store, ArchivePaths.profile) ?? HouseholdProfile(coverage: .unknown)
  }

  public func addDocument(
    caseId: String? = nil,
    kind: DocumentKind,
    filename: String,
    mime: String,
    bytes: Data,
    episode: Episode? = nil
  ) async throws -> (caseId: String, document: DocumentRecord) {
    let resolvedCaseId: String
    if let caseId {
      resolvedCaseId = caseId
      if let episode {
        _ = try await updateEpisode(caseId: caseId, episode: episode)
      }
    } else {
      resolvedCaseId = try await createCase(episode: episode ?? Episode()).id
    }

    guard try await StoreJSON.read(store, ArchivePaths.caseFile(resolvedCaseId)) as CaseRecord? != nil else {
      throw ArchiveError("That case is not in this archive.")
    }

    let documentId = id()
    let storedBlobPath = ArchivePaths.blob(resolvedCaseId, documentId)
    let document = DocumentRecord(
      id: documentId,
      caseId: resolvedCaseId,
      kind: kind,
      filename: filename,
      mime: mime,
      byteLength: bytes.count,
      sha256: sha256Hex(bytes),
      capturedAt: now(),
      blobPath: storedBlobPath
    )
    try await store.writeBytes(storedBlobPath, bytes)
    try await StoreJSON.write(store, ArchivePaths.document(resolvedCaseId, documentId), document)
    try await addJob(caseId: resolvedCaseId, kind: .storeDocument, status: .done, documentId: documentId)
    try await addJob(caseId: resolvedCaseId, kind: .extract, status: .pending, documentId: documentId)
    try await touchCase(resolvedCaseId)
    try await activity("addDocument", caseId: resolvedCaseId, ids: [documentId])
    return (resolvedCaseId, document)
  }

  public func updateEpisode(caseId: String, episode: Episode) async throws -> CaseRecord {
    var record = try await requireCase(caseId)
    record.episode.merge(episode)
    record.updatedAt = now()
    try await StoreJSON.write(store, ArchivePaths.caseFile(caseId), record)
    try await activity("updateEpisode", caseId: caseId)
    return record
  }

  public func updateDocumentKind(caseId: String, documentId: String, kind: DocumentKind) async throws -> DocumentRecord {
    guard var document: DocumentRecord = try await StoreJSON.read(store, ArchivePaths.document(caseId, documentId)) else {
      throw ArchiveError("That document is not in this case.")
    }
    document.kind = kind
    try await StoreJSON.write(store, ArchivePaths.document(caseId, documentId), document)
    try await touchCase(caseId)
    try await activity("updateDocumentKind", caseId: caseId, ids: [documentId])
    return document
  }

  public func addPage(
    caseId: String,
    documentId: String,
    filename: String,
    mime: String,
    bytes: Data,
    role: PageRole = .unknown,
    width: Int? = nil,
    height: Int? = nil
  ) async throws -> PageRecord {
    guard let document: DocumentRecord = try await StoreJSON.read(store, ArchivePaths.document(caseId, documentId)) else {
      throw ArchiveError("That document is not in this case.")
    }
    var stored = try await storedPages(caseId: caseId, documentId: documentId)
    if stored.isEmpty {
      try await writePage(
        caseId: caseId,
        page: PageRecord(
          id: id(),
          documentId: documentId,
          index: 1,
          role: .unknown,
          mime: document.mime,
          byteLength: document.byteLength,
          sha256: document.sha256,
          capturedAt: document.capturedAt,
          blobPath: document.blobPath
        )
      )
      stored = try await storedPages(caseId: caseId, documentId: documentId)
    }
    let nextIndex = (stored.map(\.index).max() ?? 0) + 1
    let pageId = id()
    let storedBlob = ArchivePaths.pageBlob(caseId, pageId)
    try await store.writeBytes(storedBlob, bytes)
    let page = PageRecord(
      id: pageId,
      documentId: documentId,
      index: nextIndex,
      role: role,
      mime: mime,
      byteLength: bytes.count,
      sha256: sha256Hex(bytes),
      capturedAt: now(),
      blobPath: storedBlob,
      width: width,
      height: height
    )
    try await writePage(caseId: caseId, page: page)
    try await touchCase(caseId)
    try await activity("addPage", caseId: caseId, ids: [pageId])
    return page
  }

  public func saveExtraction(
    caseId: String,
    documentId: String,
    method: ExtractionMethod,
    model: String? = nil,
    reader: ExtractionReader? = nil,
    header: [HeaderRead]? = nil,
    warnings: [String]? = nil,
    tokens: [OcrToken]? = nil,
    totals: Totals? = nil,
    lines: [LineDraft]
  ) async throws -> ExtractionRecord {
    _ = try await requireCase(caseId)
    guard try await StoreJSON.read(store, ArchivePaths.document(caseId, documentId)) as DocumentRecord? != nil else {
      throw ArchiveError("That document is not in this case.")
    }
    let extractionId = id()
    let tokenFile = (tokens?.isEmpty == false) ? ArchivePaths.tokens(caseId, extractionId) : nil
    let extraction = ExtractionRecord(
      id: extractionId,
      documentId: documentId,
      createdAt: now(),
      method: method,
      model: model,
      reader: reader,
      header: header,
      warnings: warnings,
      tokensPath: tokenFile,
      totals: totals,
      lines: lines.map { draft in
        LineItem(
          id: ArchivePaths.lineId(documentId, draft.lineNumber),
          documentId: documentId,
          extractionId: extractionId,
          lineNumber: draft.lineNumber,
          dateOfService: draft.dateOfService,
          code: draft.code,
          descriptionFromBill: draft.descriptionFromBill,
          units: draft.units,
          billedCents: draft.billedCents,
          allowedCents: draft.allowedCents,
          insurancePaidCents: draft.insurancePaidCents,
          patientResponsibilityCents: draft.patientResponsibilityCents,
          confidence: draft.confidence,
          provenance: draft.provenance,
          reads: draft.reads
        )
      }
    )
    if let tokenFile, let tokens {
      try await StoreJSON.write(store, tokenFile, tokens)
    }
    try await StoreJSON.write(store, ArchivePaths.extraction(caseId, extractionId), extraction)
    try await addJob(caseId: caseId, kind: .extract, status: .done, documentId: documentId)
    try await touchCase(caseId)
    try await activity("saveExtraction", caseId: caseId, ids: [extractionId])
    return extraction
  }

  public func correctLine(
    caseId: String,
    lineId: String,
    field: CorrectionField,
    value: JSONValue
  ) async throws -> Correction {
    _ = try await requireCase(caseId)
    let correction = Correction(
      id: id(),
      lineId: lineId,
      field: field,
      value: value,
      at: now()
    )
    var corrections: [Correction] = try await readList(ArchivePaths.corrections(caseId))
    corrections.append(correction)
    try await StoreJSON.write(store, ArchivePaths.corrections(caseId), corrections)
    try await activity("correctLine", caseId: caseId, ids: [correction.id])
    return correction
  }

  public func assertFact(caseId: String, key: String, value: JSONValue) async throws -> Assertion {
    _ = try await requireCase(caseId)
    let assertion = Assertion(id: id(), key: key, value: value, at: now())
    var assertions: [Assertion] = try await readList(ArchivePaths.assertions(caseId))
    assertions.append(assertion)
    try await StoreJSON.write(store, ArchivePaths.assertions(caseId), assertions)
    try await activity("assertFact", caseId: caseId, ids: [assertion.id])
    return assertion
  }

  public func saveAction(
    caseId: String,
    kind: ActionKind,
    basedOnRunId: String,
    body: String
  ) async throws -> ActionRecord {
    _ = try await requireCase(caseId)
    guard let run: AnalysisRun = try await StoreJSON.read(store, ArchivePaths.run(caseId, basedOnRunId)) else {
      throw ArchiveError("That analysis run is not in this case.")
    }
    _ = run
    let stamp = now()
    let action = ActionRecord(
      id: id(),
      caseId: caseId,
      kind: kind,
      basedOnRunId: basedOnRunId,
      revision: 1,
      body: body,
      state: .draft,
      createdAt: stamp,
      updatedAt: stamp
    )
    try await StoreJSON.write(store, ArchivePaths.action(caseId, action.id), action)
    try await activity("saveAction", caseId: caseId, ids: [action.id])
    return action
  }

  public func markActionSent(caseId: String, actionId: String) async throws -> ActionRecord {
    guard var action: ActionRecord = try await StoreJSON.read(store, ArchivePaths.action(caseId, actionId)) else {
      throw ArchiveError("That letter is not in this case.")
    }
    let stamp = now()
    action.state = .sent
    action.sentAt = stamp
    action.updatedAt = stamp
    try await StoreJSON.write(store, ArchivePaths.action(caseId, action.id), action)
    try await activity("markActionSent", caseId: caseId, ids: [action.id])
    return action
  }

  public func saveRun(caseId: String, draft: AnalysisRunDraft) async throws -> AnalysisRun {
    _ = try await requireCase(caseId)
    let run = AnalysisRun(
      id: id(),
      caseId: caseId,
      createdAt: now(),
      analyzerVersions: draft.analyzerVersions,
      findings: draft.findings,
      benchmarks: draft.benchmarks,
      protections: draft.protections,
      deadlines: draft.deadlines,
      blocked: draft.blocked,
      summary: draft.summary
    )
    try await StoreJSON.write(store, ArchivePaths.run(caseId, run.id), run)
    try await addJob(caseId: caseId, kind: .analyze, status: .done, documentId: nil)
    try await touchCase(caseId)
    try await activity("saveRun", caseId: caseId, ids: [run.id])
    return run
  }

  public func project(caseId: String) async throws -> CaseView {
    let record = try await requireCase(caseId)
    let documents: [DocumentRecord] = try await readRecords(ArchivePaths.casePrefix(caseId) + "documents/")
    let pages = try await pagesFor(caseId: caseId, documents: documents)
    let extractions: [ExtractionRecord] = try await readRecords(ArchivePaths.casePrefix(caseId) + "extractions/")
    let corrections: [Correction] = try await readList(ArchivePaths.corrections(caseId))
    let runs: [AnalysisRun] = try await readRecords(ArchivePaths.casePrefix(caseId) + "runs/")
      .sorted { $0.createdAt < $1.createdAt }
    return CaseView(
      caseId: caseId,
      episode: record.episode,
      profile: try await getProfile(),
      documents: documents,
      pages: pages,
      lines: resolveLines(extractions: extractions, corrections: corrections),
      extractions: extractions,
      assertions: try await readList(ArchivePaths.assertions(caseId)),
      runs: runs,
      actions: try await readRecords(ArchivePaths.casePrefix(caseId) + "actions/"),
      jobs: try await readList(ArchivePaths.jobs(caseId)),
      disclosures: try await readList(ArchivePaths.disclosures(caseId)),
      status: deriveStatus(documents: documents, extractions: extractions, runCount: runs.count)
    )
  }

  public func listCaseIds() async throws -> [String] {
    let paths = try await store.list("cases/")
    var ids = Set<String>()
    for path in paths {
      let parts = path.split(separator: "/")
      if parts.count > 1 {
        ids.insert(String(parts[1]))
      }
    }
    return ids.sorted()
  }

  public func readBytes(path: String) async throws -> Data? {
    try await store.readBytes(path)
  }

  public func recordDisclosure(
    caseId: String,
    vendor: String,
    purpose: String,
    categories: [String],
    documentIds: [String]? = nil
  ) async throws -> Disclosure {
    _ = try await requireCase(caseId)
    let disclosure = Disclosure(
      id: id(),
      at: now(),
      vendor: vendor,
      purpose: purpose,
      categories: categories,
      caseId: caseId,
      documentIds: documentIds
    )
    var disclosures: [Disclosure] = try await readList(ArchivePaths.disclosures(caseId))
    disclosures.append(disclosure)
    try await StoreJSON.write(store, ArchivePaths.disclosures(caseId), disclosures)
    try await activity("recordDisclosure", caseId: caseId, ids: [disclosure.id])
    return disclosure
  }

  public func exportBundle(passphrase: String? = nil) async throws -> ArchiveBundle {
    try await activity("exportBundle")
    return try await MarshalRecords.exportBundle(store: store, passphrase: passphrase)
  }

  public func replaceWithBundle(_ bundle: ArchiveBundle, passphrase: String? = nil) async throws {
    try await store.clearAll()
    try await importBundle(bundle, store: store, passphrase: passphrase)
    try await activity("importBundle")
  }

  public static func importLibrary(
    bundle: ArchiveBundle,
    store: any ArchiveStore,
    passphrase: String? = nil,
    now: (@Sendable () -> String)? = nil,
    id: (@Sendable () -> String)? = nil
  ) async throws -> Library {
    try await importBundle(bundle, store: store, passphrase: passphrase)
    return try await open(store: store, now: now, id: id)
  }

  private func createCase(episode: Episode = Episode()) async throws -> CaseRecord {
    let stamp = now()
    let record = CaseRecord(id: id(), createdAt: stamp, updatedAt: stamp, episode: episode)
    try await StoreJSON.write(store, ArchivePaths.caseFile(record.id), record)
    try await StoreJSON.write(store, ArchivePaths.corrections(record.id), [Correction]())
    try await StoreJSON.write(store, ArchivePaths.assertions(record.id), [Assertion]())
    try await StoreJSON.write(store, ArchivePaths.jobs(record.id), [Job]())
    try await StoreJSON.write(store, ArchivePaths.disclosures(record.id), [Disclosure]())
    return record
  }

  private func requireCase(_ caseId: String) async throws -> CaseRecord {
    guard let record: CaseRecord = try await StoreJSON.read(store, ArchivePaths.caseFile(caseId)) else {
      throw ArchiveError("That case is not in this archive.")
    }
    return record
  }

  private func touchCase(_ caseId: String) async throws {
    var record = try await requireCase(caseId)
    record.updatedAt = now()
    try await StoreJSON.write(store, ArchivePaths.caseFile(caseId), record)
  }

  private func addJob(
    caseId: String,
    kind: Job.Kind,
    status: Job.Status,
    documentId: String?
  ) async throws {
    var jobs: [Job] = try await readList(ArchivePaths.jobs(caseId))
    if kind == .extract, let documentId {
      if let index = jobs.firstIndex(where: {
        $0.kind == .extract && $0.documentId == documentId && $0.status == .pending
      }), status == .done {
        jobs[index].status = .done
        jobs[index].updatedAt = now()
        try await StoreJSON.write(store, ArchivePaths.jobs(caseId), jobs)
        return
      }
    }
    jobs.append(
      Job(
        id: id(),
        kind: kind,
        status: status,
        documentId: documentId,
        error: nil,
        updatedAt: now()
      )
    )
    try await StoreJSON.write(store, ArchivePaths.jobs(caseId), jobs)
  }

  private func pagesFor(caseId: String, documents: [DocumentRecord]) async throws -> [PageRecord] {
    let stored: [PageRecord] = try await readRecords(ArchivePaths.casePrefix(caseId) + "pages/")
    var pages: [PageRecord] = []
    for document in documents {
      let own = stored.filter { $0.documentId == document.id }.sorted { $0.index < $1.index }
      if own.isEmpty {
        pages.append(
          PageRecord(
            id: "\(document.id):page1",
            documentId: document.id,
            index: 1,
            role: .unknown,
            mime: document.mime,
            byteLength: document.byteLength,
            sha256: document.sha256,
            capturedAt: document.capturedAt,
            blobPath: document.blobPath
          )
        )
      } else {
        pages.append(contentsOf: own)
      }
    }
    return pages
  }

  private func storedPages(caseId: String, documentId: String) async throws -> [PageRecord] {
    let stored: [PageRecord] = try await readRecords(ArchivePaths.casePrefix(caseId) + "pages/")
    return stored.filter { $0.documentId == documentId }
  }

  private func writePage(caseId: String, page: PageRecord) async throws {
    try await StoreJSON.write(store, ArchivePaths.pageRecord(caseId, page.id), page)
  }

  private func readList<T: Decodable>(_ path: String) async throws -> [T] {
    try await StoreJSON.read(store, path) ?? []
  }

  private func readRecords<T: Decodable>(_ prefix: String) async throws -> [T] {
    let paths = try await store.list(prefix).filter { $0.hasSuffix(".json") }
    var records: [T] = []
    for path in paths {
      if let record: T = try await StoreJSON.read(store, path) {
        records.append(record)
      }
    }
    return records
  }

  private func activity(_ command: String, caseId: String? = nil, ids: [String]? = nil) async throws {
    let entry = ActivityEntry(at: now(), command: command, caseId: caseId, ids: ids)
    let line = try JSONEncoder().encode(entry) + Data("\n".utf8)
    if let current = try await store.readBytes(ArchivePaths.activity) {
      try await store.writeBytes(ArchivePaths.activity, current + line)
    } else {
      try await store.writeBytes(ArchivePaths.activity, line)
    }
  }
}
