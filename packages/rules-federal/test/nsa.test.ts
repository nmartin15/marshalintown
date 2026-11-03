import { federalAnalyzer } from "../src/index.js";
import type { AnalysisInput, Assertion } from "@marshal/records";

const analyzer = federalAnalyzer();

it("opens a good faith estimate dispute inside the dollar and day rules", () => {
  const result = analyzer.run(
    input({
      coverage: "self_pay",
      assertions: [fact("goodFaithEstimateCents", 10_000), fact("initialBillDate", "2026-03-01")],
      billed: 50_000,
      now: "2026-04-02",
    }),
  );
  const dispute = result.protections?.find((item) => item.id === "gfe-dispute");
  expect(dispute?.applies).toBe("yes");
  expect(dispute?.explanation).toContain("$25");
  expect(result.deadlines?.[0]?.dueOn).toBe("2026-06-29");
});

it("stays closed when the gap is under $400", () => {
  const result = analyzer.run(
    input({
      coverage: "uninsured",
      assertions: [fact("goodFaithEstimateCents", 10_000)],
      billed: 49_900,
    }),
  );
  expect(result.protections?.find((item) => item.id === "gfe-dispute")?.applies).toBe("no");
});

it("does not offer the estimate dispute when insurance was used", () => {
  const result = analyzer.run(
    input({
      coverage: "fully_insured",
      assertions: [fact("usedInsurance", true), fact("goodFaithEstimateCents", 10_000)],
      billed: 80_000,
    }),
  );
  expect(result.protections?.find((item) => item.id === "gfe-dispute")?.applies).toBe("no");
});

it("needs the written estimate", () => {
  const result = analyzer.run(input({ coverage: "self_pay", billed: 80_000 }));
  expect(result.protections?.find((item) => item.id === "gfe-dispute")?.applies).toBe("no");
  expect(result.protections?.find((item) => item.id === "gfe-dispute")?.explanation).toContain("written good faith estimate");
});

it("does not apply the commercial balance-billing ban to a ground ambulance", () => {
  const result = analyzer.run(input({ coverage: "fully_insured", careSetting: "ground_ambulance" }));
  expect(result.protections?.find((item) => item.id === "nsa-balance-billing")?.applies).toBe("no");
});

it("leaves a commercial emergency visit as maybe", () => {
  const result = analyzer.run(input({ coverage: "fully_insured", careSetting: "emergency", network: "out" }));
  const protection = result.protections?.find((item) => item.id === "nsa-balance-billing");
  expect(protection?.applies).toBe("maybe");
  expect(protection?.explanation).toContain("emergency");
});

it("treats a scheduled in-network visit as outside the surprise-bill ban", () => {
  const result = analyzer.run(input({ coverage: "self_funded", careSetting: "scheduled", network: "in" }));
  expect(result.protections?.find((item) => item.id === "nsa-balance-billing")?.applies).toBe("no");
});

function fact(key: string, value: Assertion["value"]): Assertion {
  return { id: key, key, value, at: "2026-04-01T00:00:00.000Z" };
}

function input(options: {
  coverage: AnalysisInput["profile"]["coverage"];
  assertions?: Assertion[];
  billed?: number;
  now?: string;
  careSetting?: AnalysisInput["episode"]["careSetting"];
  network?: AnalysisInput["episode"]["network"];
}): AnalysisInput {
  return {
    now: options.now ?? "2026-04-02",
    caseId: "case",
    episode: { careSetting: options.careSetting, network: options.network },
    profile: { coverage: options.coverage },
    documents: [],
    pages: [],
    lines: [],
    extractions:
      options.billed === undefined
        ? []
        : [
            {
              id: "ext",
              documentId: "doc",
              createdAt: "2026-04-01",
              method: "text",
              totals: { billedCents: options.billed },
              lines: [],
            },
          ],
    assertions: options.assertions ?? [],
    runs: [],
    actions: [],
    jobs: [],
    disclosures: [],
    status: "ready_to_analyze",
  };
}
