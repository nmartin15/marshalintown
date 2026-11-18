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

const SAMPLE_LOCALITIES = ["wa-seattle", "wa-spokane", "wa-rural", "national"] as const;

/** Medicare-shaped facility cents by locality: seattle, spokane, rural, national. */
const SAMPLE_FACILITY_RATES: Record<string, [number, number, number, number]> = {
  // ED E/M
  "99281": [8_000, 7_600, 7_200, 7_500],
  "99282": [11_000, 10_400, 9_900, 10_200],
  "99283": [15_000, 14_200, 13_500, 14_000],
  "99284": [22_000, 20_800, 19_800, 20_500],
  "99285": [32_000, 30_200, 28_800, 29_500],
  // Imaging
  "71046": [8_000, 7_400, 7_000, 7_000],
  "70450": [20_000, 18_500, 17_500, 18_000],
  "74177": [38_000, 35_500, 33_800, 34_500],
  "76700": [12_500, 11_800, 11_200, 11_500],
  // Labs / cardiac
  "80053": [2_400, 2_200, 2_100, 2_200],
  "85025": [1_800, 1_700, 1_600, 1_650],
  "81001": [900, 850, 800, 820],
  "84484": [3_600, 3_400, 3_200, 3_300],
  "93000": [3_200, 3_000, 2_800, 2_900],
  // Common ED add-ons
  "36415": [600, 560, 530, 550],
  "96365": [14_000, 13_200, 12_500, 12_800],
};

function buildFacilityRows(rates: Record<string, [number, number, number, number]>): FeeSchedule["rows"] {
  return Object.entries(rates).flatMap(([code, amounts]) =>
    SAMPLE_LOCALITIES.map((locality, index) => ({
      code,
      year: 2026,
      locality,
      setting: "facility" as const,
      amountCents: amounts[index]!,
    })),
  );
}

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
  zipToLocality: {
    "98101": "wa-seattle",
    "98104": "wa-seattle",
    "99201": "wa-spokane",
    "98801": "wa-rural",
  },
  localityMarkups: {
    "wa-seattle": 2.8,
    "wa-spokane": 2.4,
    "wa-rural": 2.2,
    national: 2.5,
  },
  rows: buildFacilityRows(SAMPLE_FACILITY_RATES),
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
