import Foundation

public let schemaVersion = 1

public typealias Cents = Int

public enum CoverageKind: String, Codable, Sendable {
  case selfPay = "self_pay"
  case uninsured
  case medicare
  case medicaid
  case fullyInsured = "fully_insured"
  case selfFunded = "self_funded"
  case unknown
}

public enum DocumentKind: String, Codable, Sendable {
  case summaryBill = "summary_bill"
  case itemizedBill = "itemized_bill"
  case eob
  case goodFaithEstimate = "good_faith_estimate"
  case denial
  case other
  case unknown
}

public enum ActionKind: String, Codable, Sendable {
  case requestItemizedBill = "request_itemized_bill"
  case requestCharityCare = "request_charity_care"
  case disputeProviderBill = "dispute_provider_bill"
  case appealInsurerDenial = "appeal_insurer_denial"
  case nsaComplaint = "nsa_complaint"
  case gfeDispute = "gfe_dispute"
}

public enum FacilityKind: String, Codable, Sendable {
  case hospital
  case office
  case other
  case unknown
}

public enum CareSetting: String, Codable, Sendable {
  case emergency
  case scheduled
  case groundAmbulance = "ground_ambulance"
  case unknown
}

public enum NetworkStatus: String, Codable, Sendable {
  case `in`
  case out
  case unknown
}

public enum Confidence: String, Codable, Sendable {
  case high
  case medium
  case low
}

public enum Severity: String, Codable, Sendable {
  case info
  case review
  case likelyError = "likely_error"
}

public enum Applies: String, Codable, Sendable {
  case yes
  case no
  case maybe
  case unknown
}

public struct Citation: Codable, Sendable, Equatable {
  public var title: String
  public var publisher: String
  public var url: String
  public var version: String
  public var effectiveFrom: String
  public var effectiveTo: String?

  public init(
    title: String,
    publisher: String,
    url: String,
    version: String,
    effectiveFrom: String,
    effectiveTo: String? = nil
  ) {
    self.title = title
    self.publisher = publisher
    self.url = url
    self.version = version
    self.effectiveFrom = effectiveFrom
    self.effectiveTo = effectiveTo
  }
}

public enum CodeSystem: String, Codable, Sendable {
  case CPT
  case HCPCS
  case REV
  case DRG
  case NDC
  case UNKNOWN
}

public struct CodeRef: Codable, Sendable, Equatable {
  public var system: CodeSystem
  public var value: String
  public var modifiers: [String]

  public init(system: CodeSystem, value: String, modifiers: [String] = []) {
    self.system = system
    self.value = value
    self.modifiers = modifiers
  }
}

public struct NormalizedBox: Codable, Sendable, Equatable {
  public var pageIndex: Int
  public var x: Double
  public var y: Double
  public var width: Double
  public var height: Double

  public init(pageIndex: Int, x: Double, y: Double, width: Double, height: Double) {
    self.pageIndex = pageIndex
    self.x = x
    self.y = y
    self.width = width
    self.height = height
  }
}

public struct Provenance: Codable, Sendable, Equatable {
  public var documentId: String
  public var pageIndex: Int?
  public var pageId: String?
  public var snippet: String?
  public var box: NormalizedBox?

  public init(
    documentId: String,
    pageIndex: Int? = nil,
    pageId: String? = nil,
    snippet: String? = nil,
    box: NormalizedBox? = nil
  ) {
    self.documentId = documentId
    self.pageIndex = pageIndex
    self.pageId = pageId
    self.snippet = snippet
    self.box = box
  }
}

public enum ReadField: String, Codable, Sendable {
  case dateOfService
  case code
  case descriptionFromBill
  case units
  case billedCents
  case allowedCents
  case insurancePaidCents
  case patientResponsibilityCents
  case revenueCode
}

public struct FieldRead: Codable, Sendable, Equatable {
  public var field: ReadField
  public var raw: String
  public var confidence: Confidence
  public var box: NormalizedBox?

  public init(field: ReadField, raw: String, confidence: Confidence, box: NormalizedBox? = nil) {
    self.field = field
    self.raw = raw
    self.confidence = confidence
    self.box = box
  }
}

public enum HeaderField: String, Codable, Sendable {
  case providerName
  case facilityName
  case payerName
  case accountRef
  case statementDate
  case serviceStart
  case serviceEnd
  case totalBilled
  case amountDue
  case patientResponsibility
}

public struct HeaderRead: Codable, Sendable, Equatable {
  public var field: HeaderField
  public var raw: String
  public var value: JSONValue?
  public var confidence: Confidence
  public var box: NormalizedBox?
}

public struct OcrToken: Codable, Sendable, Equatable {
  public var pageIndex: Int
  public var text: String
  public var confidence: Double
  public var box: NormalizedBox

  public init(pageIndex: Int, text: String, confidence: Double, box: NormalizedBox) {
    self.pageIndex = pageIndex
    self.text = text
    self.confidence = confidence
    self.box = box
  }
}

public enum PageRole: String, Codable, Sendable {
  case summary
  case itemized
  case eob
  case other
  case unknown
}

public enum JSONValue: Codable, Sendable, Equatable {
  case null
  case string(String)
  case number(Double)
  case bool(Bool)
  case array([JSONValue])
  case object([String: JSONValue])

  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Int.self) {
      self = .number(Double(value))
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else if let value = try? container.decode([String: JSONValue].self) {
      self = .object(value)
    } else {
      throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
    }
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .null: try container.encodeNil()
    case .string(let value): try container.encode(value)
    case .number(let value):
      if value.rounded() == value, value >= Double(Int.min), value <= Double(Int.max) {
        try container.encode(Int(value))
      } else {
        try container.encode(value)
      }
    case .bool(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    }
  }

  public var stringValue: String? {
    if case .string(let value) = self { return value }
    return nil
  }

  public var intValue: Int? {
    if case .number(let value) = self, value.rounded() == value { return Int(value) }
    return nil
  }

  public var boolValue: Bool? {
    if case .bool(let value) = self { return value }
    return nil
  }
}

public struct Manifest: Codable, Sendable {
  public var schemaVersion: Int
  public var id: String
  public var createdAt: String
}

public struct HouseholdProfile: Codable, Sendable, Equatable {
  public var state: String?
  public var householdSize: Int?
  public var annualIncomeCents: Cents?
  public var coverage: CoverageKind

  public init(
    state: String? = nil,
    householdSize: Int? = nil,
    annualIncomeCents: Cents? = nil,
    coverage: CoverageKind = .unknown
  ) {
    self.state = state
    self.householdSize = householdSize
    self.annualIncomeCents = annualIncomeCents
    self.coverage = coverage
  }
}

public struct Episode: Codable, Sendable, Equatable {
  public var providerName: String?
  public var facilityName: String?
  public var payerName: String?
  public var accountRef: String?
  public var serviceStart: String?
  public var serviceEnd: String?
  public var zip: String?
  public var hospitalId: String?
  public var facilityKind: FacilityKind?
  public var careSetting: CareSetting?
  public var network: NetworkStatus?

  public init(
    providerName: String? = nil,
    facilityName: String? = nil,
    payerName: String? = nil,
    accountRef: String? = nil,
    serviceStart: String? = nil,
    serviceEnd: String? = nil,
    zip: String? = nil,
    hospitalId: String? = nil,
    facilityKind: FacilityKind? = nil,
    careSetting: CareSetting? = nil,
    network: NetworkStatus? = nil
  ) {
    self.providerName = providerName
    self.facilityName = facilityName
    self.payerName = payerName
    self.accountRef = accountRef
    self.serviceStart = serviceStart
    self.serviceEnd = serviceEnd
    self.zip = zip
    self.hospitalId = hospitalId
    self.facilityKind = facilityKind
    self.careSetting = careSetting
    self.network = network
  }

  public mutating func merge(_ other: Episode) {
    providerName = other.providerName ?? providerName
    facilityName = other.facilityName ?? facilityName
    payerName = other.payerName ?? payerName
    accountRef = other.accountRef ?? accountRef
    serviceStart = other.serviceStart ?? serviceStart
    serviceEnd = other.serviceEnd ?? serviceEnd
    zip = other.zip ?? zip
    hospitalId = other.hospitalId ?? hospitalId
    facilityKind = other.facilityKind ?? facilityKind
    careSetting = other.careSetting ?? careSetting
    network = other.network ?? network
  }
}

public struct CaseRecord: Codable, Sendable {
  public var id: String
  public var createdAt: String
  public var updatedAt: String
  public var episode: Episode
}

public struct DocumentRecord: Codable, Sendable, Equatable {
  public var id: String
  public var caseId: String
  public var kind: DocumentKind
  public var filename: String
  public var mime: String
  public var byteLength: Int
  public var sha256: String
  public var capturedAt: String
  public var blobPath: String

  public init(
    id: String,
    caseId: String,
    kind: DocumentKind,
    filename: String,
    mime: String,
    byteLength: Int,
    sha256: String,
    capturedAt: String,
    blobPath: String
  ) {
    self.id = id
    self.caseId = caseId
    self.kind = kind
    self.filename = filename
    self.mime = mime
    self.byteLength = byteLength
    self.sha256 = sha256
    self.capturedAt = capturedAt
    self.blobPath = blobPath
  }
}

public struct PageRecord: Codable, Sendable, Equatable {
  public var id: String
  public var documentId: String
  public var index: Int
  public var role: PageRole
  public var mime: String
  public var byteLength: Int
  public var sha256: String
  public var capturedAt: String
  public var blobPath: String
  public var width: Int?
  public var height: Int?
}

public struct Totals: Codable, Sendable, Equatable {
  public var billedCents: Cents?
  public var amountDueCents: Cents?
  public var patientResponsibilityCents: Cents?
  public var insurancePaidCents: Cents?

  public init(
    billedCents: Cents? = nil,
    amountDueCents: Cents? = nil,
    patientResponsibilityCents: Cents? = nil,
    insurancePaidCents: Cents? = nil
  ) {
    self.billedCents = billedCents
    self.amountDueCents = amountDueCents
    self.patientResponsibilityCents = patientResponsibilityCents
    self.insurancePaidCents = insurancePaidCents
  }
}

public struct LineItem: Codable, Sendable, Equatable {
  public var id: String
  public var documentId: String
  public var extractionId: String
  public var lineNumber: Int
  public var dateOfService: String?
  public var code: CodeRef?
  public var descriptionFromBill: String?
  public var units: Double?
  public var billedCents: Cents?
  public var allowedCents: Cents?
  public var insurancePaidCents: Cents?
  public var patientResponsibilityCents: Cents?
  public var confidence: Confidence
  public var provenance: Provenance?
  public var reads: [FieldRead]?

  public init(
    id: String,
    documentId: String,
    extractionId: String,
    lineNumber: Int,
    dateOfService: String? = nil,
    code: CodeRef? = nil,
    descriptionFromBill: String? = nil,
    units: Double? = nil,
    billedCents: Cents? = nil,
    allowedCents: Cents? = nil,
    insurancePaidCents: Cents? = nil,
    patientResponsibilityCents: Cents? = nil,
    confidence: Confidence = .high,
    provenance: Provenance? = nil,
    reads: [FieldRead]? = nil
  ) {
    self.id = id
    self.documentId = documentId
    self.extractionId = extractionId
    self.lineNumber = lineNumber
    self.dateOfService = dateOfService
    self.code = code
    self.descriptionFromBill = descriptionFromBill
    self.units = units
    self.billedCents = billedCents
    self.allowedCents = allowedCents
    self.insurancePaidCents = insurancePaidCents
    self.patientResponsibilityCents = patientResponsibilityCents
    self.confidence = confidence
    self.provenance = provenance
    self.reads = reads
  }
}

public struct LineDraft: Sendable, Equatable {
  public var lineNumber: Int
  public var dateOfService: String?
  public var code: CodeRef?
  public var descriptionFromBill: String?
  public var units: Double?
  public var billedCents: Cents?
  public var allowedCents: Cents?
  public var insurancePaidCents: Cents?
  public var patientResponsibilityCents: Cents?
  public var confidence: Confidence
  public var provenance: Provenance?
  public var reads: [FieldRead]?

  public init(
    lineNumber: Int,
    dateOfService: String? = nil,
    code: CodeRef? = nil,
    descriptionFromBill: String? = nil,
    units: Double? = nil,
    billedCents: Cents? = nil,
    allowedCents: Cents? = nil,
    insurancePaidCents: Cents? = nil,
    patientResponsibilityCents: Cents? = nil,
    confidence: Confidence = .high,
    provenance: Provenance? = nil,
    reads: [FieldRead]? = nil
  ) {
    self.lineNumber = lineNumber
    self.dateOfService = dateOfService
    self.code = code
    self.descriptionFromBill = descriptionFromBill
    self.units = units
    self.billedCents = billedCents
    self.allowedCents = allowedCents
    self.insurancePaidCents = insurancePaidCents
    self.patientResponsibilityCents = patientResponsibilityCents
    self.confidence = confidence
    self.provenance = provenance
    self.reads = reads
  }
}

public struct ExtractionReader: Codable, Sendable, Equatable {
  public var vendor: String
  public var model: String

  public init(vendor: String, model: String) {
    self.vendor = vendor
    self.model = model
  }
}

public enum ExtractionMethod: String, Codable, Sendable {
  case fixture
  case pdfText = "pdf-text"
  case vision
  case layoutOcr = "layout_ocr"
  case manual
  case text
}

public struct ExtractionRecord: Codable, Sendable, Equatable {
  public var id: String
  public var documentId: String
  public var createdAt: String
  public var method: ExtractionMethod
  public var model: String?
  public var reader: ExtractionReader?
  public var header: [HeaderRead]?
  public var warnings: [String]?
  public var tokensPath: String?
  public var totals: Totals?
  public var lines: [LineItem]
}

public enum CorrectionField: String, Codable, Sendable {
  case dateOfService
  case code
  case descriptionFromBill
  case units
  case billedCents
  case allowedCents
  case insurancePaidCents
  case patientResponsibilityCents
  case confidence
}

public struct Correction: Codable, Sendable, Equatable {
  public var id: String
  public var lineId: String
  public var field: CorrectionField
  public var value: JSONValue
  public var at: String

  public init(id: String, lineId: String, field: CorrectionField, value: JSONValue, at: String) {
    self.id = id
    self.lineId = lineId
    self.field = field
    self.value = value
    self.at = at
  }
}

public struct Assertion: Codable, Sendable, Equatable {
  public var id: String
  public var key: String
  public var value: JSONValue
  public var at: String

  public init(id: String, key: String, value: JSONValue, at: String) {
    self.id = id
    self.key = key
    self.value = value
    self.at = at
  }
}

public struct Evidence: Codable, Sendable, Equatable {
  public var label: String
  public var value: String

  public init(label: String, value: String) {
    self.label = label
    self.value = value
  }
}

public struct Finding: Codable, Sendable, Equatable, Identifiable {
  public var id: String
  public var severity: Severity
  public var category: String
  public var lineIds: [String]
  public var title: String
  public var explanation: String
  public var confidence: Confidence
  public var confidenceReason: String
  public var evidence: [Evidence]
  public var possibleErrorCents: Cents?
  public var supportsActions: [ActionKind]
  public var sources: [Citation]

  public init(
    id: String,
    severity: Severity,
    category: String,
    lineIds: [String],
    title: String,
    explanation: String,
    confidence: Confidence,
    confidenceReason: String,
    evidence: [Evidence],
    possibleErrorCents: Cents? = nil,
    supportsActions: [ActionKind],
    sources: [Citation]
  ) {
    self.id = id
    self.severity = severity
    self.category = category
    self.lineIds = lineIds
    self.title = title
    self.explanation = explanation
    self.confidence = confidence
    self.confidenceReason = confidenceReason
    self.evidence = evidence
    self.possibleErrorCents = possibleErrorCents
    self.supportsActions = supportsActions
    self.sources = sources
  }
}

public struct Benchmark: Codable, Sendable, Equatable {
  public var lineId: String
  public var status: Status
  public var schedule: String?
  public var locality: String?
  public var year: Int?
  public var medicareCents: Cents?
  public var billedToMedicare: Double?
  public var marketCents: Cents?
  public var billedToMarket: Double?
  public var markupMultiplier: Double?
  public var matchQuality: MatchQuality
  public var limitations: [String]
  public var source: Citation?

  public enum Status: String, Codable, Sendable {
    case matched
    case unmatched
    case notApplicable = "not_applicable"
  }

  public enum MatchQuality: String, Codable, Sendable {
    case localityAdjusted = "locality_adjusted"
    case nationalUnadjusted = "national_unadjusted"
    case none
  }

  public init(
    lineId: String,
    status: Status,
    schedule: String? = nil,
    locality: String? = nil,
    year: Int? = nil,
    medicareCents: Cents? = nil,
    billedToMedicare: Double? = nil,
    marketCents: Cents? = nil,
    billedToMarket: Double? = nil,
    markupMultiplier: Double? = nil,
    matchQuality: MatchQuality,
    limitations: [String],
    source: Citation? = nil
  ) {
    self.lineId = lineId
    self.status = status
    self.schedule = schedule
    self.locality = locality
    self.year = year
    self.medicareCents = medicareCents
    self.billedToMedicare = billedToMedicare
    self.marketCents = marketCents
    self.billedToMarket = billedToMarket
    self.markupMultiplier = markupMultiplier
    self.matchQuality = matchQuality
    self.limitations = limitations
    self.source = source
  }
}

public struct Protection: Codable, Sendable, Equatable, Identifiable {
  public var id: String
  public var applies: Applies
  public var title: String
  public var explanation: String
  public var minimumDiscountPercent: Int?
  public var estimatedDiscountCents: Cents?
  public var sources: [Citation]

  public init(
    id: String,
    applies: Applies,
    title: String,
    explanation: String,
    minimumDiscountPercent: Int? = nil,
    estimatedDiscountCents: Cents? = nil,
    sources: [Citation]
  ) {
    self.id = id
    self.applies = applies
    self.title = title
    self.explanation = explanation
    self.minimumDiscountPercent = minimumDiscountPercent
    self.estimatedDiscountCents = estimatedDiscountCents
    self.sources = sources
  }
}

public struct Deadline: Codable, Sendable, Equatable {
  public var id: String
  public var title: String
  public var dueOn: String?
  public var reason: String
  public var sources: [Citation]

  public init(id: String, title: String, dueOn: String? = nil, reason: String, sources: [Citation]) {
    self.id = id
    self.title = title
    self.dueOn = dueOn
    self.reason = reason
    self.sources = sources
  }
}

public struct AnalysisRun: Codable, Sendable, Equatable {
  public var id: String
  public var caseId: String
  public var createdAt: String
  public var analyzerVersions: [AnalyzerVersion]
  public var findings: [Finding]
  public var benchmarks: [Benchmark]
  public var protections: [Protection]
  public var deadlines: [Deadline]
  public var blocked: [BlockedAnalyzer]
  public var summary: AnalysisSummary

  public struct AnalyzerVersion: Codable, Sendable, Equatable {
    public var id: String
    public var version: String

    public init(id: String, version: String) {
      self.id = id
      self.version = version
    }
  }

  public struct BlockedAnalyzer: Codable, Sendable, Equatable {
    public var analyzerId: String
    public var missingFacts: [String]

    public init(analyzerId: String, missingFacts: [String]) {
      self.analyzerId = analyzerId
      self.missingFacts = missingFacts
    }
  }

  public struct AnalysisSummary: Codable, Sendable, Equatable {
    public var billedCents: Cents?
    public var amountDueCents: Cents?
    public var possibleErrorCents: Cents
    public var charityCare: CharityCareSummary?

    public init(
      billedCents: Cents? = nil,
      amountDueCents: Cents? = nil,
      possibleErrorCents: Cents,
      charityCare: CharityCareSummary? = nil
    ) {
      self.billedCents = billedCents
      self.amountDueCents = amountDueCents
      self.possibleErrorCents = possibleErrorCents
      self.charityCare = charityCare
    }

    public struct CharityCareSummary: Codable, Sendable, Equatable {
      public var applies: Applies
      public var minimumDiscountPercent: Int?
      public var estimatedDiscountCents: Cents?
      public var reason: String

      public init(
        applies: Applies,
        minimumDiscountPercent: Int? = nil,
        estimatedDiscountCents: Cents? = nil,
        reason: String
      ) {
        self.applies = applies
        self.minimumDiscountPercent = minimumDiscountPercent
        self.estimatedDiscountCents = estimatedDiscountCents
        self.reason = reason
      }
    }
  }
}

public struct AnalysisRunDraft: Sendable {
  public var analyzerVersions: [AnalysisRun.AnalyzerVersion]
  public var findings: [Finding]
  public var benchmarks: [Benchmark]
  public var protections: [Protection]
  public var deadlines: [Deadline]
  public var blocked: [AnalysisRun.BlockedAnalyzer]
  public var summary: AnalysisRun.AnalysisSummary

  public init(
    analyzerVersions: [AnalysisRun.AnalyzerVersion] = [],
    findings: [Finding] = [],
    benchmarks: [Benchmark] = [],
    protections: [Protection] = [],
    deadlines: [Deadline] = [],
    blocked: [AnalysisRun.BlockedAnalyzer] = [],
    summary: AnalysisRun.AnalysisSummary
  ) {
    self.analyzerVersions = analyzerVersions
    self.findings = findings
    self.benchmarks = benchmarks
    self.protections = protections
    self.deadlines = deadlines
    self.blocked = blocked
    self.summary = summary
  }
}

public enum ActionState: String, Codable, Sendable {
  case draft
  case exported
  case sent
}

public struct ActionRecord: Codable, Sendable, Equatable {
  public var id: String
  public var caseId: String
  public var kind: ActionKind
  public var basedOnRunId: String
  public var revision: Int
  public var body: String
  public var state: ActionState
  public var createdAt: String
  public var updatedAt: String
  public var sentAt: String?

  public init(
    id: String,
    caseId: String,
    kind: ActionKind,
    basedOnRunId: String,
    revision: Int,
    body: String,
    state: ActionState,
    createdAt: String,
    updatedAt: String,
    sentAt: String? = nil
  ) {
    self.id = id
    self.caseId = caseId
    self.kind = kind
    self.basedOnRunId = basedOnRunId
    self.revision = revision
    self.body = body
    self.state = state
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.sentAt = sentAt
  }
}

public struct Job: Codable, Sendable, Equatable {
  public var id: String
  public var kind: Kind
  public var status: Status
  public var documentId: String?
  public var error: String?
  public var updatedAt: String

  public enum Kind: String, Codable, Sendable {
    case storeDocument = "store_document"
    case extract
    case analyze
  }

  public enum Status: String, Codable, Sendable {
    case pending
    case done
    case failed
    case blocked
  }
}

public struct Disclosure: Codable, Sendable, Equatable, Identifiable {
  public var id: String
  public var at: String
  public var vendor: String
  public var purpose: String
  public var categories: [String]
  public var caseId: String?
  public var documentIds: [String]?

  public init(
    id: String,
    at: String,
    vendor: String,
    purpose: String,
    categories: [String],
    caseId: String? = nil,
    documentIds: [String]? = nil
  ) {
    self.id = id
    self.at = at
    self.vendor = vendor
    self.purpose = purpose
    self.categories = categories
    self.caseId = caseId
    self.documentIds = documentIds
  }
}

public enum CaseStatus: String, Codable, Sendable {
  case empty
  case needsExtraction = "needs_extraction"
  case needsItemizedBill = "needs_itemized_bill"
  case readyToAnalyze = "ready_to_analyze"
  case analyzed
}

public struct ResolvedLine: Sendable, Equatable, Identifiable {
  public var id: String
  public var documentId: String
  public var extractionId: String
  public var lineNumber: Int
  public var dateOfService: String?
  public var code: CodeRef?
  public var descriptionFromBill: String?
  public var units: Double?
  public var billedCents: Cents?
  public var allowedCents: Cents?
  public var insurancePaidCents: Cents?
  public var patientResponsibilityCents: Cents?
  public var confidence: Confidence
  public var provenance: Provenance?
  public var reads: [FieldRead]?
  public var correctedFields: [CorrectionField]

  public init(from line: LineItem, correctedFields: [CorrectionField] = []) {
    self.id = line.id
    self.documentId = line.documentId
    self.extractionId = line.extractionId
    self.lineNumber = line.lineNumber
    self.dateOfService = line.dateOfService
    self.code = line.code
    self.descriptionFromBill = line.descriptionFromBill
    self.units = line.units
    self.billedCents = line.billedCents
    self.allowedCents = line.allowedCents
    self.insurancePaidCents = line.insurancePaidCents
    self.patientResponsibilityCents = line.patientResponsibilityCents
    self.confidence = line.confidence
    self.provenance = line.provenance
    self.reads = line.reads
    self.correctedFields = correctedFields
  }
}

public struct CaseView: Sendable {
  public var caseId: String
  public var episode: Episode
  public var profile: HouseholdProfile
  public var documents: [DocumentRecord]
  public var pages: [PageRecord]
  public var lines: [ResolvedLine]
  public var extractions: [ExtractionRecord]
  public var assertions: [Assertion]
  public var runs: [AnalysisRun]
  public var actions: [ActionRecord]
  public var jobs: [Job]
  public var disclosures: [Disclosure]
  public var status: CaseStatus

  public init(
    caseId: String,
    episode: Episode,
    profile: HouseholdProfile,
    documents: [DocumentRecord],
    pages: [PageRecord],
    lines: [ResolvedLine],
    extractions: [ExtractionRecord],
    assertions: [Assertion],
    runs: [AnalysisRun],
    actions: [ActionRecord],
    jobs: [Job],
    disclosures: [Disclosure],
    status: CaseStatus
  ) {
    self.caseId = caseId
    self.episode = episode
    self.profile = profile
    self.documents = documents
    self.pages = pages
    self.lines = lines
    self.extractions = extractions
    self.assertions = assertions
    self.runs = runs
    self.actions = actions
    self.jobs = jobs
    self.disclosures = disclosures
    self.status = status
  }
}

public struct AnalysisInput: Sendable {
  public var caseId: String
  public var episode: Episode
  public var profile: HouseholdProfile
  public var documents: [DocumentRecord]
  public var pages: [PageRecord]
  public var lines: [ResolvedLine]
  public var extractions: [ExtractionRecord]
  public var assertions: [Assertion]
  public var runs: [AnalysisRun]
  public var actions: [ActionRecord]
  public var jobs: [Job]
  public var disclosures: [Disclosure]
  public var status: CaseStatus
  public var now: String

  public init(view: CaseView, now: String) {
    self.caseId = view.caseId
    self.episode = view.episode
    self.profile = view.profile
    self.documents = view.documents
    self.pages = view.pages
    self.lines = view.lines
    self.extractions = view.extractions
    self.assertions = view.assertions
    self.runs = view.runs
    self.actions = view.actions
    self.jobs = view.jobs
    self.disclosures = view.disclosures
    self.status = view.status
    self.now = now
  }
}

public struct AnalyzerOutput: Sendable {
  public var findings: [Finding]?
  public var benchmarks: [Benchmark]?
  public var protections: [Protection]?
  public var deadlines: [Deadline]?
  public var blocked: [String]?

  public init(
    findings: [Finding]? = nil,
    benchmarks: [Benchmark]? = nil,
    protections: [Protection]? = nil,
    deadlines: [Deadline]? = nil,
    blocked: [String]? = nil
  ) {
    self.findings = findings
    self.benchmarks = benchmarks
    self.protections = protections
    self.deadlines = deadlines
    self.blocked = blocked
  }
}

public protocol Analyzer: Sendable {
  var id: String { get }
  var version: String { get }
  func run(_ input: AnalysisInput) -> AnalyzerOutput
}

public struct ActivityEntry: Codable, Sendable {
  public var at: String
  public var command: String
  public var caseId: String?
  public var ids: [String]?
}

public struct ArchiveError: Error, LocalizedError, Sendable {
  public var message: String

  public init(_ message: String) {
    self.message = message
  }

  public var errorDescription: String? { message }
}
