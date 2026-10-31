import type { DocumentKind, Episode, LineDraft, Totals } from "@marshal/records";

export type ParsedBill = {
  kind: DocumentKind;
  episode: Episode;
  totals: Totals;
  lines: LineDraft[];
};

const KINDS = new Set<DocumentKind>([
  "summary_bill",
  "itemized_bill",
  "eob",
  "good_faith_estimate",
  "denial",
  "other",
  "unknown",
]);

export function parseBillText(source: string): ParsedBill {
  const episode: Episode = {};
  const totals: Totals = {};
  const lines: LineDraft[] = [];
  let kind: DocumentKind = "unknown";

  for (const rawLine of source.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) continue;
    const [head, ...rest] = line.split(/\s+/);
    const value = rest.join(" ");
    switch (head) {
      case "DOCUMENT":
        if (!KINDS.has(value as DocumentKind)) throw new Error(`Unknown document type ${value}.`);
        kind = value as DocumentKind;
        break;
      case "PROVIDER":
        episode.providerName = value;
        break;
      case "FACILITY":
        episode.facilityName = value;
        break;
      case "PAYER":
        episode.payerName = value;
        break;
      case "ACCOUNT":
        episode.accountRef = value;
        break;
      case "SERVICE":
        episode.serviceStart = value;
        episode.serviceEnd = value;
        break;
      case "ZIP":
        episode.zip = value;
        break;
      case "HOSPITAL":
        episode.hospitalId = value;
        break;
      case "FACILITY_KIND":
        episode.facilityKind = value as Episode["facilityKind"];
        break;
      case "TOTAL":
        totals.billedCents = integer(value, "TOTAL");
        break;
      case "DUE":
        totals.amountDueCents = integer(value, "DUE");
        break;
      case "PATIENT":
        totals.patientResponsibilityCents = integer(value, "PATIENT");
        break;
      case "LINE":
        lines.push(parseLine(line));
        break;
      default:
        throw new Error(`Unknown bill line: ${head}`);
    }
  }

  if (lines.length === 0 && kind === "unknown") throw new Error("The bill text did not include any lines.");
  return { kind, episode, totals, lines };
}

function parseLine(line: string): LineDraft {
  const match = line.match(/^LINE\s+(\d+)\s+(\d{4}-\d{2}-\d{2})\s+(\S+)\s+"([^"]*)"\s+(\d+(?:\.\d+)?)\s+(\d+)(?:\s+(.+))?$/);
  if (!match) throw new Error(`A line could not be read: ${line}`);
  const [, lineNumber, date, code, description, units, billed, modifierText] = match;
  const modifiers = modifierText ? modifierText.split(",").map((item) => item.trim()).filter(Boolean) : [];
  return {
    lineNumber: Number(lineNumber),
    dateOfService: date,
    code: code === "-" ? undefined : { system: "CPT", value: code ?? "", modifiers },
    descriptionFromBill: description,
    units: Number(units),
    billedCents: Number(billed),
    confidence: "high",
  };
}

function integer(value: string, label: string): number {
  if (!/^\d+$/.test(value)) throw new Error(`${label} must be a whole number of cents.`);
  return Number(value);
}
