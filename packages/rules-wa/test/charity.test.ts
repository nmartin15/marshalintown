import { charityCareAnalyzer, charityDiscountPercent, povertyGuidelineCents, type HospitalDirectory } from "../src/index.js";
import type { AnalysisInput } from "@marshal/records";

const directory: HospitalDirectory = {
  version: "test",
  citation: {
    title: "Demo hospital tiers",
    publisher: "Marshal fixtures",
    url: "fixture://hospitals",
    version: "test",
    effectiveFrom: "2026-01-01",
  },
  lookup(id) {
    if (id === "large") return "tier1";
    if (id === "small") return "tier2";
    return undefined;
  },
};

const analyzer = charityCareAnalyzer(directory);
const twoPerson = povertyGuidelineCents(2026, 2)!;
const onePerson = povertyGuidelineCents(2026, 1)!;

it("gives a large hospital a full write-off at 250 percent of poverty", () => {
  const result = analyzer.run(input({ hospitalId: "large", income: Math.floor((twoPerson * 250) / 100) }));
  const protection = result.protections?.[0];
  expect(protection?.applies).toBe("yes");
  expect(protection?.minimumDiscountPercent).toBe(100);
  expect(protection?.estimatedDiscountCents).toBe(18_000);
  expect(protection?.explanation).toContain("$180.00");
  expect(protection?.explanation).not.toContain("$3,010.00");
  expect(protection?.explanation).toContain("not the Department of Health");
});

it("gives a smaller hospital 75 percent at the same income", () => {
  const result = analyzer.run(input({ hospitalId: "small", income: Math.floor((twoPerson * 250) / 100) }));
  expect(result.protections?.[0]?.minimumDiscountPercent).toBe(75);
  expect(result.protections?.[0]?.explanation).toMatch(/assets/i);
});

it("moves to the next band one cent above a threshold", () => {
  expect(charityDiscountPercent("tier1", onePerson * 3, onePerson)).toBe(100);
  expect(charityDiscountPercent("tier1", onePerson * 3 + 1, onePerson)).toBe(75);
  expect(charityDiscountPercent("tier2", Math.floor((twoPerson * 250) / 100) + 1, twoPerson)).toBe(50);
});

it("does not apply the hospital discount to an office visit", () => {
  const result = analyzer.run(input({ facilityKind: "office", income: 1_000 }));
  expect(result.protections?.[0]?.applies).toBe("no");
});

it("shows both tiers when the hospital is not on the list", () => {
  const result = analyzer.run(input({ hospitalId: "missing", income: Math.floor((twoPerson * 250) / 100) }));
  expect(result.protections?.[0]?.applies).toBe("maybe");
  expect(result.protections?.[0]?.explanation).toContain("100%");
  expect(result.protections?.[0]?.explanation).toContain("75%");
});

it("does not invent a percent for care before July 2022", () => {
  const result = analyzer.run(input({ hospitalId: "large", income: 1_000, serviceStart: "2022-06-01" }));
  expect(result.protections?.[0]?.applies).toBe("unknown");
  expect(result.protections?.[0]?.minimumDiscountPercent).toBeUndefined();
});

it("stops when the state is not Washington", () => {
  const result = analyzer.run(input({ state: "OR", hospitalId: "large", income: 1_000 }));
  expect(result.protections?.[0]?.applies).toBe("no");
});

it("asks for income instead of guessing", () => {
  const result = analyzer.run(input({ hospitalId: "large" }));
  expect(result.blocked).toContain("annual household income");
});

function input(options: {
  hospitalId?: string;
  income?: number;
  facilityKind?: "hospital" | "office";
  state?: string;
  serviceStart?: string;
}): AnalysisInput {
  return {
    now: "2026-04-02",
    caseId: "case",
    episode: {
      facilityKind: options.facilityKind ?? "hospital",
      facilityName: "Northwater Hospital",
      hospitalId: options.hospitalId,
      serviceStart: options.serviceStart ?? "2026-03-02",
    },
    profile: {
      state: options.state ?? "WA",
      householdSize: 2,
      annualIncomeCents: options.income,
      coverage: "fully_insured",
    },
    documents: [],
    pages: [],
    lines: [],
    extractions: [
      {
        id: "ext",
        documentId: "doc",
        createdAt: "2026-04-01",
        method: "text",
        totals: { billedCents: 301_000, patientResponsibilityCents: 18_000 },
        lines: [],
      },
    ],
    assertions: [],
    runs: [],
    actions: [],
    jobs: [],
    disclosures: [],
    status: "ready_to_analyze",
  };
}
