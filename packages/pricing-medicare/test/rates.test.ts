import { medicareAnalyzer, lookupRate, type FeeSchedule } from "../src/index.js";
import { runAnalyzers } from "@marshal/analyze";
import type { CaseView, ResolvedLine } from "@marshal/records";

const schedule: FeeSchedule = {
  id: "test-schedule",
  citation: {
    title: "Test fee schedule",
    publisher: "Marshal fixtures",
    url: "fixture://test-fees",
    version: "test",
    effectiveFrom: "2026-01-01",
  },
  zipToLocality: { "98101": "wa-seattle" },
  localityMarkups: {
    "wa-seattle": 2.8,
    national: 2.5,
  },
  rows: [
    { code: "70450", year: 2026, locality: "wa-seattle", setting: "facility", amountCents: 20_000 },
    { code: "70450", year: 2026, locality: "national", setting: "facility", amountCents: 18_000 },
  ],
};

it("uses a local rate and markup when the ZIP and setting are known", () => {
  const match = lookupRate(schedule, { code: "70450", year: 2026, zip: "98101", setting: "facility" });
  expect(match?.matchQuality).toBe("locality_adjusted");
  expect(match?.amountCents).toBe(20_000);
  expect(match?.markupMultiplier).toBe(2.8);
  expect(match?.marketCents).toBe(56_000);
});

it("flags a wide local gap against the market estimate and leaves error dollars at zero", () => {
  // 240_000 / 56_000 ≈ 4.29× market (≥ 3)
  const run = runAnalyzers(bill(240_000, "98101"), [medicareAnalyzer(schedule)], "2026-04-02");
  expect(run.findings.map((finding) => finding.category)).toContain("above_medicare_baseline");
  expect(run.summary.possibleErrorCents).toBe(0);
  expect(run.benchmarks[0]?.marketCents).toBe(56_000);
  expect(run.benchmarks[0]?.billedToMarket).toBe(4.29);
  expect(run.findings[0]?.explanation).toContain("not, by itself, proof of a billing error");
  expect(run.findings[0]?.explanation).not.toMatch(/overcharg|\billegal\b/i);
});

it("does not flag a modest gap above Medicare that is near the market estimate", () => {
  // 60_000 is 3× Medicare but only ~1.07× market
  const run = runAnalyzers(bill(60_000, "98101"), [medicareAnalyzer(schedule)], "2026-04-02");
  expect(run.findings).toHaveLength(0);
  expect(run.benchmarks[0]?.billedToMedicare).toBe(3);
  expect(run.benchmarks[0]?.billedToMarket).toBe(1.07);
});

it("does not flag a wide gap when the billed amount was hard to read", () => {
  const view = bill(240_000, "98101");
  view.lines[0] = {
    ...view.lines[0]!,
    reads: [{ field: "billedCents", raw: "2,4O0.00", confidence: "low" }],
  };
  const run = runAnalyzers(view, [medicareAnalyzer(schedule)], "2026-04-02");
  expect(run.findings.map((finding) => finding.category)).not.toContain("above_medicare_baseline");
  expect(run.summary.possibleErrorCents).toBe(0);
  expect(run.benchmarks[0]?.limitations.join(" ")).toContain("hard to read");
});

it("shows a national rate without a wide-gap flag when the ZIP is missing", () => {
  const run = runAnalyzers(bill(240_000), [medicareAnalyzer(schedule)], "2026-04-02");
  expect(run.benchmarks[0]?.matchQuality).toBe("national_unadjusted");
  expect(run.benchmarks[0]?.marketCents).toBe(45_000);
  expect(run.findings).toHaveLength(0);
});

function bill(billedCents: number, zip?: string): CaseView {
  const line: ResolvedLine = {
    id: "doc:L1",
    documentId: "doc",
    extractionId: "ext",
    lineNumber: 1,
    dateOfService: "2026-03-02",
    code: { system: "CPT", value: "70450", modifiers: [] },
    descriptionFromBill: "CT scan, head",
    units: 1,
    billedCents,
    confidence: "high",
    correctedFields: [],
  };
  return {
    caseId: "case",
    episode: { serviceStart: "2026-03-02", facilityKind: "hospital", zip },
    profile: { coverage: "unknown" },
    documents: [],
    pages: [],
    lines: [line],
    extractions: [],
    assertions: [],
    runs: [],
    actions: [],
    jobs: [],
    disclosures: [],
    status: "ready_to_analyze",
  };
}
