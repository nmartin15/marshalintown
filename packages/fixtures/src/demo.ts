import {
  analyzeCase,
  confidenceAnalyzer,
  duplicateAnalyzer,
  itemizedBillAnalyzer,
  mathAnalyzer,
  parseBillText,
} from "@marshal/analyze";
import { medicareAnalyzer, type FeeSchedule } from "@marshal/pricing-medicare";
import { Library, MemoryStore, type Analyzer } from "@marshal/records";
import { federalAnalyzer } from "@marshal/rules-federal";
import { charityCareAnalyzer, type HospitalDirectory } from "@marshal/rules-wa";

export const sampleSchedule: FeeSchedule = {
  id: "sample-2026",
  citation: {
    title: "Marshal sample fee schedule",
    publisher: "Marshal fixtures",
    url: "fixture://sample-fee-schedule",
    version: "sample-2026",
    effectiveFrom: "2026-01-01",
    effectiveTo: "2026-12-31",
  },
  zipToLocality: { "98101": "wa-seattle" },
  rows: [
    { code: "99283", year: 2026, locality: "wa-seattle", setting: "facility", amountCents: 15_000 },
    { code: "99283", year: 2026, locality: "national", setting: "facility", amountCents: 14_000 },
    { code: "71046", year: 2026, locality: "wa-seattle", setting: "facility", amountCents: 8_000 },
    { code: "71046", year: 2026, locality: "national", setting: "facility", amountCents: 7_000 },
    { code: "70450", year: 2026, locality: "wa-seattle", setting: "facility", amountCents: 20_000 },
    { code: "70450", year: 2026, locality: "national", setting: "facility", amountCents: 18_000 },
  ],
};

export const demoDirectory: HospitalDirectory = {
  version: "demo-2026",
  citation: {
    title: "Demo hospital tiers",
    publisher: "Marshal fixtures",
    url: "fixture://demo-hospitals",
    version: "demo-2026",
    effectiveFrom: "2026-01-01",
  },
  lookup(hospitalId) {
    if (hospitalId === "demo-northwater") return "tier1";
    if (hospitalId === "demo-smalltown") return "tier2";
    return undefined;
  },
};

export const DEMO_BILL = `DOCUMENT itemized_bill
PROVIDER Northwater Hospital
FACILITY Northwater Hospital
ACCOUNT A-100
SERVICE 2026-03-02
ZIP 98101
HOSPITAL demo-northwater
FACILITY_KIND hospital
TOTAL 301000
DUE 18000
PATIENT 18000
LINE 1 2026-03-02 99283 "Emergency visit, moderate" 1 45000
LINE 2 2026-03-02 71046 "Chest x-ray, two views" 1 8000
LINE 3 2026-03-02 71046 "Chest x-ray, two views" 1 8000
LINE 4 2026-03-02 70450 "CT scan, head" 1 240000
`;

export function demoAnalyzers(): Analyzer[] {
  return [
    itemizedBillAnalyzer(),
    confidenceAnalyzer(),
    duplicateAnalyzer(),
    mathAnalyzer(),
    medicareAnalyzer(sampleSchedule),
    charityCareAnalyzer(demoDirectory),
    federalAnalyzer(),
  ];
}

export async function loadDemoLibrary(): Promise<Library> {
  const library = await Library.create(new MemoryStore());
  await library.setProfile({
    state: "WA",
    householdSize: 2,
    annualIncomeCents: 5_410_000,
    coverage: "fully_insured",
  });
  const caseId = await ingestTextBill(library, DEMO_BILL);
  await library.updateEpisode(caseId, { careSetting: "emergency", network: "out" });
  await analyzeCase(library, caseId, demoAnalyzers(), "2026-04-02");
  return library;
}

export async function ingestTextBill(library: Library, text: string): Promise<string> {
  const parsed = parseBillText(text);
  const added = await library.addDocument({
    kind: parsed.kind,
    filename: "bill.txt",
    mime: "text/plain",
    bytes: new TextEncoder().encode(text),
    episode: parsed.episode,
  });
  await library.saveExtraction({
    caseId: added.caseId,
    documentId: added.document.id,
    method: "text",
    totals: parsed.totals,
    lines: parsed.lines,
  });
  return added.caseId;
}
