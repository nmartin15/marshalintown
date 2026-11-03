import { Library, MemoryStore, type AnalysisRun, type CaseView, type Finding, type ResolvedLine } from "@marshal/records";
import { confidenceAnalyzer, duplicateAnalyzer, itemizedBillAnalyzer, mathAnalyzer } from "../src/checks.js";
import {
  BANNED_REPORT_PATTERN,
  callCard,
  charityCareLetter,
  disputeProviderLetter,
  itemizedBillLetter,
  parseBillText,
  renderReport,
  runAnalyzers,
} from "../src/index.js";

const analyzers = [itemizedBillAnalyzer(), confidenceAnalyzer(), duplicateAnalyzer(), mathAnalyzer()];

it("flags a repeated code and counts only the extra charge", async () => {
  const library = await Library.create(new MemoryStore());
  const { caseId, document } = await library.addDocument({
    kind: "itemized_bill",
    filename: "bill.txt",
    mime: "text/plain",
    bytes: new TextEncoder().encode("bill"),
  });
  await library.saveExtraction({
    caseId,
    documentId: document.id,
    method: "text",
    lines: [
      lineDraft(1, 8_000),
      lineDraft(2, 8_000),
    ],
  });
  const run = runAnalyzers(await library.project(caseId), analyzers, "2026-04-02");
  const flag = run.findings.find((finding) => finding.category === "duplicate");
  expect(flag?.severity).toBe("likely_error");
  expect(flag?.confidence).toBe("high");
  expect(run.summary.possibleErrorCents).toBe(8_000);
});

it("does not treat a professional and technical component as copies", () => {
  const run = runAnalyzers(
    base({
      lines: [
        resolved({ id: "a", lineNumber: 1, modifiers: ["26"] }),
        resolved({ id: "b", lineNumber: 2, modifiers: ["TC"] }),
      ],
    }),
    analyzers,
    "2026-04-02",
  );
  expect(run.findings.some((finding) => finding.category === "duplicate")).toBe(false);
});

it("flags a total that does not match the lines without calling it savings", () => {
  const run = runAnalyzers(
    base({
      lines: [resolved({ id: "doc:L1", documentId: "doc", billedCents: 2_000 })],
      extractions: [
        {
          id: "ext",
          documentId: "doc",
          createdAt: "2026-04-01",
          method: "text",
          totals: { billedCents: 9_000 },
          lines: [],
        },
      ],
    }),
    analyzers,
    "2026-04-02",
  );
  expect(run.findings.some((finding) => finding.category === "math")).toBe(true);
  expect(run.summary.possibleErrorCents).toBe(0);
});

it("asks for an itemized bill and does not invent a code", () => {
  const run = runAnalyzers(
    base({
      documents: [
        {
          id: "doc",
          caseId: "case",
          kind: "summary_bill",
          filename: "sum.txt",
          mime: "text/plain",
          byteLength: 1,
          sha256: "abc",
          capturedAt: "2026-04-01",
          blobPath: "cases/case/blobs/doc",
        },
      ],
      lines: [resolved({ code: undefined, descriptionFromBill: "Hospital stay" })],
    }),
    analyzers,
    "2026-04-02",
  );
  expect(run.findings.some((finding) => finding.id === "needs-itemized-bill")).toBe(true);
  expect(run.benchmarks).toHaveLength(0);
  expect(run.summary.possibleErrorCents).toBe(0);
});

it("keeps report and letter text inside the honesty rules", () => {
  const view = base({
    episode: {
      providerName: "Northwater Hospital",
      facilityName: "Northwater Hospital",
      serviceStart: "2026-03-02",
      facilityKind: "hospital",
    },
    profile: { coverage: "fully_insured", state: "WA", householdSize: 2 },
    lines: [resolved({ confidence: "low" })],
  });
  const draft = runAnalyzers(view, analyzers, "2026-04-02");
  const report = renderReport(view, { ...draft, id: "run", caseId: "case", createdAt: "2026-04-02" });
  expect(report).toContain("not legal, medical, or financial advice");
  expect(report).not.toMatch(BANNED_REPORT_PATTERN);
  expect(itemizedBillLetter(view, "2026-04-02").body).not.toMatch(BANNED_REPORT_PATTERN);
  expect(charityCareLetter(view, "2026-04-02").body).not.toMatch(BANNED_REPORT_PATTERN);
  expect(charityCareLetter(view, "2026-04-02").body).not.toContain("$");
});

it("parses fixture bill text", () => {
  const parsed = parseBillText(`DOCUMENT itemized_bill
PROVIDER Northwater Hospital
TOTAL 45000
LINE 1 2026-03-02 99283 "Emergency visit, moderate" 1 45000
`);
  expect(parsed.lines[0]?.code?.value).toBe("99283");
  expect(parsed.lines[0]?.billedCents).toBe(45_000);
});

it("blocks a letter when the provider name is missing", () => {
  expect(itemizedBillLetter(base(), "2026-04-02").missingFacts).toContain("provider name");
});

it("names the repeated line and the extra dollars in the dispute letter", () => {
  const view = billed({
    lines: [
      resolved({ id: "a", lineNumber: 2, billedCents: 8_000 }),
      resolved({ id: "b", lineNumber: 3, billedCents: 8_000 }),
    ],
    findings: [
      {
        id: "duplicate-a-b",
        severity: "likely_error",
        category: "duplicate",
        lineIds: ["a", "b"],
        title: "Code 71046 appears more than once on the same day.",
        explanation: "The same code was billed twice.",
        confidence: "high",
        confidenceReason: "The code and date match.",
        evidence: [],
        possibleErrorCents: 8_000,
        supportsActions: ["dispute_provider_bill"],
        sources: [],
      },
    ],
  });
  const letter = disputeProviderLetter(view, "2026-04-02");
  const card = callCard(view, "2026-04-02");
  expect(letter.body).toContain("code 71046");
  expect(letter.body).toContain("Line 2");
  expect(letter.body).toContain("Line 3");
  expect(letter.body).toContain("$80.00");
  expect(letter.body).toContain("remove the extra $80.00");
  expect(letter.body).not.toMatch(BANNED_REPORT_PATTERN);
  expect(card.body).toContain("71046");
  expect(card.body).toContain("You decide what to say");
  expect(card.body).not.toMatch(BANNED_REPORT_PATTERN);
});

it("does not ask to remove a charge when the duplicate read was uncertain", () => {
  const view = billed({
    lines: [resolved({ id: "a", lineNumber: 2 }), resolved({ id: "b", lineNumber: 3 })],
    findings: [
      {
        id: "duplicate-a-b",
        severity: "review",
        category: "duplicate",
        lineIds: ["a", "b"],
        title: "Code 71046 appears more than once on the same day.",
        explanation: "One read was uncertain.",
        confidence: "low",
        confidenceReason: "One line was hard to read.",
        evidence: [],
        supportsActions: ["dispute_provider_bill"],
        sources: [],
      },
    ],
  });
  const letter = disputeProviderLetter(view, "2026-04-02").body ?? "";
  expect(letter).toContain("not asking you to remove");
  expect(letter).not.toContain("remove the extra");
});

it("asks about a wide gap without calling it Medicare or a refund", () => {
  const view = billed({
    lines: [resolved({ id: "a", lineNumber: 4, code: { system: "CPT", value: "70450", modifiers: [] }, billedCents: 240_000 })],
    findings: [
      {
        id: "wide-gap-a",
        severity: "review",
        category: "above_medicare_baseline",
        lineIds: ["a"],
        title: "This charge is 12 times the loaded benchmark.",
        explanation:
          "The bill asks for $2,400.00. The loaded benchmark lists $200.00 for code 70450 in your area. This gap is not, by itself, proof of a billing error. Ask the provider for the contracted rate or the discount.",
        confidence: "medium",
        confidenceReason: "The file may not be your insurer's contract.",
        evidence: [],
        supportsActions: ["dispute_provider_bill"],
        sources: [],
      },
    ],
  });
  const letter = disputeProviderLetter(view, "2026-04-02").body ?? "";
  expect(letter).toContain("70450");
  expect(letter).toContain("not, by itself, proof of a billing error");
  expect(letter).not.toContain("Medicare");
  expect(letter).not.toMatch(BANNED_REPORT_PATTERN);
});

it("writes no dispute letter when the checks have nothing to ask", () => {
  const draft = disputeProviderLetter(base({ episode: { providerName: "Northwater Hospital" } }), "2026-04-02");
  expect(draft.body).toBeUndefined();
  expect(draft.missingFacts).toContain("a charge these checks can ask about");
});

function lineDraft(lineNumber: number, billedCents: number) {
  return {
    lineNumber,
    dateOfService: "2026-03-02",
    code: { system: "CPT" as const, value: "71046", modifiers: [] },
    descriptionFromBill: "Chest x-ray",
    units: 1,
    billedCents,
    confidence: "high" as const,
  };
}

function base(overrides: Partial<CaseView> = {}): CaseView {
  return {
    caseId: "case",
    episode: {},
    profile: { coverage: "unknown" },
    documents: [],
    pages: [],
    lines: [],
    extractions: [],
    assertions: [],
    runs: [],
    actions: [],
    jobs: [],
    disclosures: [],
    status: "ready_to_analyze",
    ...overrides,
  };
}

function billed(options: { lines: ResolvedLine[]; findings: Finding[] }): CaseView {
  const run: AnalysisRun = {
    id: "run",
    caseId: "case",
    createdAt: "2026-04-02",
    analyzerVersions: [],
    findings: options.findings,
    benchmarks: [],
    protections: [],
    deadlines: [],
    blocked: [],
    summary: { possibleErrorCents: 0 },
  };
  return base({
    episode: { providerName: "Northwater Hospital", serviceStart: "2026-03-02", accountRef: "A-100" },
    lines: options.lines,
    runs: [run],
  });
}

function resolved(overrides: Partial<ResolvedLine> & { modifiers?: string[] } = {}): ResolvedLine {
  const { modifiers, ...rest } = overrides;
  return {
    id: "line-1",
    documentId: "doc",
    extractionId: "ext",
    lineNumber: 1,
    dateOfService: "2026-03-02",
    descriptionFromBill: "Chest x-ray",
    units: 1,
    billedCents: 8_000,
    confidence: "high",
    correctedFields: [],
    ...rest,
    code: "code" in rest ? rest.code : { system: "CPT", value: "71046", modifiers: modifiers ?? [] },
  };
}
