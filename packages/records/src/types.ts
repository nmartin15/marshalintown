export const SCHEMA_VERSION = 1 as const;

export type Cents = number;

export type CoverageKind =
  | "self_pay"
  | "uninsured"
  | "medicare"
  | "medicaid"
  | "fully_insured"
  | "self_funded"
  | "unknown";

export type DocumentKind =
  | "summary_bill"
  | "itemized_bill"
  | "eob"
  | "good_faith_estimate"
  | "denial"
  | "other"
  | "unknown";

export type ActionKind =
  | "request_itemized_bill"
  | "request_charity_care"
  | "dispute_provider_bill"
  | "appeal_insurer_denial"
  | "nsa_complaint"
  | "gfe_dispute";

export type FacilityKind = "hospital" | "office" | "other" | "unknown";

export type CareSetting = "emergency" | "scheduled" | "ground_ambulance" | "unknown";

export type NetworkStatus = "in" | "out" | "unknown";

export type Confidence = "high" | "medium" | "low";

export type Severity = "info" | "review" | "likely_error";

export type Applies = "yes" | "no" | "maybe" | "unknown";

export type Citation = {
  title: string;
  publisher: string;
  url: string;
  version: string;
  effectiveFrom: string;
  effectiveTo?: string;
};

export type CodeSystem = "CPT" | "HCPCS" | "REV" | "DRG" | "NDC" | "UNKNOWN";

export type CodeRef = {
  system: CodeSystem;
  value: string;
  modifiers: string[];
};

export type NormalizedBox = {
  pageIndex: number;
  x: number;
  y: number;
  width: number;
  height: number;
};

export type Provenance = {
  documentId: string;
  pageIndex?: number;
  pageId?: string;
  snippet?: string;
  box?: NormalizedBox;
};

export type ReadField =
  | "dateOfService"
  | "code"
  | "descriptionFromBill"
  | "units"
  | "billedCents"
  | "allowedCents"
  | "insurancePaidCents"
  | "patientResponsibilityCents"
  | "revenueCode";

export type FieldRead = {
  field: ReadField;
  raw: string;
  confidence: Confidence;
  box?: NormalizedBox;
};

export type HeaderField =
  | "providerName"
  | "facilityName"
  | "payerName"
  | "accountRef"
  | "statementDate"
  | "serviceStart"
  | "serviceEnd"
  | "totalBilled"
  | "amountDue"
  | "patientResponsibility";

export type HeaderRead = {
  field: HeaderField;
  raw: string;
  value?: string | number;
  confidence: Confidence;
  box?: NormalizedBox;
};

export type OcrToken = {
  pageIndex: number;
  text: string;
  confidence: number;
  box: NormalizedBox;
};

export type PageRole = "summary" | "itemized" | "eob" | "other" | "unknown";

export type Json =
  | null
  | string
  | number
  | boolean
  | Json[]
  | { [key: string]: Json };

export type Manifest = {
  schemaVersion: typeof SCHEMA_VERSION;
  id: string;
  createdAt: string;
};

export type HouseholdProfile = {
  state?: string;
  householdSize?: number;
  annualIncomeCents?: Cents;
  coverage: CoverageKind;
};

export type Episode = {
  providerName?: string;
  facilityName?: string;
  payerName?: string;
  accountRef?: string;
  serviceStart?: string;
  serviceEnd?: string;
  zip?: string;
  hospitalId?: string;
  facilityKind?: FacilityKind;
  careSetting?: CareSetting;
  network?: NetworkStatus;
};

export type CaseRecord = {
  id: string;
  createdAt: string;
  updatedAt: string;
  episode: Episode;
};

export type DocumentRecord = {
  id: string;
  caseId: string;
  kind: DocumentKind;
  filename: string;
  mime: string;
  byteLength: number;
  sha256: string;
  capturedAt: string;
  blobPath: string;
};

export type PageRecord = {
  id: string;
  documentId: string;
  index: number;
  role: PageRole;
  mime: string;
  byteLength: number;
  sha256: string;
  capturedAt: string;
  blobPath: string;
  width?: number;
  height?: number;
};

export type Totals = {
  billedCents?: Cents;
  amountDueCents?: Cents;
  patientResponsibilityCents?: Cents;
  insurancePaidCents?: Cents;
};

export type LineItem = {
  id: string;
  documentId: string;
  extractionId: string;
  lineNumber: number;
  dateOfService?: string;
  code?: CodeRef;
  descriptionFromBill?: string;
  units?: number;
  billedCents?: Cents;
  allowedCents?: Cents;
  insurancePaidCents?: Cents;
  patientResponsibilityCents?: Cents;
  confidence: Confidence;
  provenance?: Provenance;
  reads?: FieldRead[];
};

export type LineDraft = Omit<LineItem, "id" | "documentId" | "extractionId">;

export type ExtractionReader = {
  vendor: string;
  model: string;
};

export type ExtractionRecord = {
  id: string;
  documentId: string;
  createdAt: string;
  method: "fixture" | "pdf-text" | "vision" | "manual" | "text";
  model?: string;
  reader?: ExtractionReader;
  header?: HeaderRead[];
  warnings?: string[];
  tokensPath?: string;
  totals?: Totals;
  lines: LineItem[];
};

export type CorrectionField =
  | "dateOfService"
  | "code"
  | "descriptionFromBill"
  | "units"
  | "billedCents"
  | "allowedCents"
  | "insurancePaidCents"
  | "patientResponsibilityCents"
  | "confidence";

export type Correction = {
  id: string;
  lineId: string;
  field: CorrectionField;
  value: Json;
  at: string;
};

export type Assertion = {
  id: string;
  key: string;
  value: Json;
  at: string;
};

export type Evidence = {
  label: string;
  value: string;
};

export type Finding = {
  id: string;
  severity: Severity;
  category: string;
  lineIds: string[];
  title: string;
  explanation: string;
  confidence: Confidence;
  confidenceReason: string;
  evidence: Evidence[];
  possibleErrorCents?: Cents;
  supportsActions: ActionKind[];
  sources: Citation[];
};

export type Benchmark = {
  lineId: string;
  status: "matched" | "unmatched" | "not_applicable";
  schedule?: "medicare_pfs";
  locality?: string;
  year?: number;
  medicareCents?: Cents;
  billedToMedicare?: number;
  /** Medicare × locality markup — typical local market estimate for Phase 1. */
  marketCents?: Cents;
  billedToMarket?: number;
  markupMultiplier?: number;
  matchQuality: "locality_adjusted" | "national_unadjusted" | "none";
  limitations: string[];
  source?: Citation;
};

export type Protection = {
  id: string;
  applies: Applies;
  title: string;
  explanation: string;
  minimumDiscountPercent?: number;
  estimatedDiscountCents?: Cents;
  sources: Citation[];
};

export type Deadline = {
  id: string;
  title: string;
  dueOn?: string;
  reason: string;
  sources: Citation[];
};

export type AnalysisRun = {
  id: string;
  caseId: string;
  createdAt: string;
  analyzerVersions: { id: string; version: string }[];
  findings: Finding[];
  benchmarks: Benchmark[];
  protections: Protection[];
  deadlines: Deadline[];
  blocked: { analyzerId: string; missingFacts: string[] }[];
  summary: {
    billedCents?: Cents;
    amountDueCents?: Cents;
    possibleErrorCents: Cents;
    charityCare?: {
      applies: Applies;
      minimumDiscountPercent?: number;
      estimatedDiscountCents?: Cents;
      reason: string;
    };
  };
};

export type AnalysisRunDraft = Omit<AnalysisRun, "id" | "caseId" | "createdAt">;

export type ActionState = "draft" | "exported" | "sent";

export type ActionRecord = {
  id: string;
  caseId: string;
  kind: ActionKind;
  basedOnRunId: string;
  revision: number;
  body: string;
  state: ActionState;
  createdAt: string;
  updatedAt: string;
  sentAt?: string;
};

export type Job = {
  id: string;
  kind: "store_document" | "extract" | "analyze";
  status: "pending" | "done" | "failed" | "blocked";
  documentId?: string;
  error?: string;
  updatedAt: string;
};

export type Disclosure = {
  id: string;
  at: string;
  vendor: string;
  purpose: string;
  categories: string[];
  caseId?: string;
  documentIds?: string[];
};

export type CaseStatus =
  | "empty"
  | "needs_extraction"
  | "needs_itemized_bill"
  | "ready_to_analyze"
  | "analyzed";

export type ResolvedLine = LineItem & {
  correctedFields: CorrectionField[];
};

export type CaseView = {
  caseId: string;
  episode: Episode;
  profile: HouseholdProfile;
  documents: DocumentRecord[];
  pages: PageRecord[];
  lines: ResolvedLine[];
  extractions: ExtractionRecord[];
  assertions: Assertion[];
  runs: AnalysisRun[];
  actions: ActionRecord[];
  jobs: Job[];
  disclosures: Disclosure[];
  status: CaseStatus;
};

export type AnalysisInput = CaseView & {
  now: string;
};

export type AnalyzerOutput = {
  findings?: Finding[];
  benchmarks?: Benchmark[];
  protections?: Protection[];
  deadlines?: Deadline[];
  blocked?: string[];
};

export interface Analyzer {
  id: string;
  version: string;
  run(input: AnalysisInput): AnalyzerOutput;
}

export type ActivityEntry = {
  at: string;
  command: string;
  caseId?: string;
  ids?: string[];
};
