import type {
  Assertion,
  CaseStatus,
  Correction,
  CorrectionField,
  DocumentRecord,
  ExtractionRecord,
  ResolvedLine,
} from "./types.js";

const EDITABLE = new Set<CorrectionField>([
  "dateOfService",
  "code",
  "descriptionFromBill",
  "units",
  "billedCents",
  "allowedCents",
  "insurancePaidCents",
  "patientResponsibilityCents",
  "confidence",
]);

export function resolveLines(extractions: ExtractionRecord[], corrections: Correction[]): ResolvedLine[] {
  const latestByDocument = new Map<string, ExtractionRecord>();
  for (const extraction of extractions) {
    const current = latestByDocument.get(extraction.documentId);
    if (!current || extraction.createdAt >= current.createdAt) latestByDocument.set(extraction.documentId, extraction);
  }

  const lines = new Map<string, ResolvedLine>();
  for (const extraction of latestByDocument.values()) {
    for (const line of extraction.lines) {
      lines.set(line.id, { ...line, code: line.code ? { ...line.code, modifiers: [...line.code.modifiers] } : undefined, correctedFields: [] });
    }
  }

  const ordered = [...corrections].sort((left, right) => left.at.localeCompare(right.at) || left.id.localeCompare(right.id));
  for (const correction of ordered) {
    const line = lines.get(correction.lineId);
    if (!line || !EDITABLE.has(correction.field)) continue;
    applyCorrection(line, correction);
    line.correctedFields.push(correction.field);
  }
  return [...lines.values()].sort((left, right) => left.lineNumber - right.lineNumber || left.id.localeCompare(right.id));
}

export function deriveStatus(documents: DocumentRecord[], extractions: ExtractionRecord[], runCount: number): CaseStatus {
  if (documents.length === 0) return "empty";
  if (extractions.length === 0) return "needs_extraction";
  const hasItemized = documents.some((document) => document.kind === "itemized_bill" || document.kind === "eob");
  const summaryOnly = documents.some((document) => document.kind === "summary_bill") && !hasItemized;
  if (summaryOnly) return "needs_itemized_bill";
  if (runCount === 0) return "ready_to_analyze";
  return "analyzed";
}

export function latestAssertion(assertions: Assertion[], key: string): Assertion | undefined {
  return assertions.filter((assertion) => assertion.key === key).sort((left, right) => left.at.localeCompare(right.at)).at(-1);
}

function applyCorrection(line: ResolvedLine, correction: Correction): void {
  const value = correction.value;
  switch (correction.field) {
    case "dateOfService":
    case "descriptionFromBill":
      if (typeof value === "string") line[correction.field] = value;
      return;
    case "units":
    case "billedCents":
    case "allowedCents":
    case "insurancePaidCents":
    case "patientResponsibilityCents":
      if (typeof value === "number") line[correction.field] = value;
      return;
    case "confidence":
      if (value === "high" || value === "medium" || value === "low") line.confidence = value;
      return;
    case "code":
      if (isCode(value)) line.code = value;
      return;
    default:
      return;
  }
}

function isCode(value: unknown): value is ResolvedLine["code"] & object {
  if (!value || typeof value !== "object") return false;
  const code = value as { system?: unknown; value?: unknown; modifiers?: unknown };
  return typeof code.system === "string" && typeof code.value === "string" && Array.isArray(code.modifiers);
}
