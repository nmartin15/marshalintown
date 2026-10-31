import {
  addDays,
  daysBetween,
  formatCents,
  latestAssertion,
  type Analyzer,
  type Assertion,
  type Citation,
  type Protection,
} from "@marshal/records";

const GFE_GAP_CENTS = 40_000;
const GFE_WINDOW_DAYS = 120;

export const GFE_RULE: Citation = {
  title: "Requirements for the patient-provider dispute resolution process",
  publisher: "U.S. Department of Health and Human Services",
  url: "https://www.ecfr.gov/current/title-45/subtitle-A/subchapter-B/part-149/subpart-G/section-149.620",
  version: "45 CFR 149.620",
  effectiveFrom: "2022-01-01",
};

export const NSA_OVERVIEW: Citation = {
  title: "No Surprises Act consumer protections",
  publisher: "Centers for Medicare & Medicaid Services",
  url: "https://www.cms.gov/nosurprises",
  version: "CMS No Surprises overview, reviewed 2026-10-31",
  effectiveFrom: "2022-01-01",
};

export function federalAnalyzer(): Analyzer {
  return {
    id: "us-no-surprises",
    version: "2026.1",
    run(input) {
      const protections: Protection[] = [];
      const deadlines = [];
      const missing: string[] = [];
      if (input.profile.coverage === "unknown") missing.push("coverage");
      if (missing.length > 0) return { blocked: missing, protections: [] };

      protections.push(balanceBilling(input.profile.coverage, input.episode.careSetting, input.episode.network));

      const usedInsurance = latestAssertion(input.assertions, "usedInsurance")?.value;
      const selfPay =
        usedInsurance === false ||
        ((input.profile.coverage === "self_pay" || input.profile.coverage === "uninsured") && usedInsurance !== true);
      const estimate = numberFact(input, "goodFaithEstimateCents");
      const billed = billedTotal(input);
      const initialBillDate = stringFact(input, "initialBillDate");

      if (!selfPay) {
        protections.push({
          id: "gfe-dispute",
          applies: "no",
          title: "Good faith estimate dispute",
          explanation:
            "This dispute is for a person who did not use insurance for the visit. The coverage on this case does not show that. If you did not use insurance, say so and enter the written estimate.",
          sources: [GFE_RULE],
        });
      } else if (estimate === undefined) {
        protections.push({
          id: "gfe-dispute",
          applies: "no",
          title: "Good faith estimate dispute",
          explanation:
            "The federal dispute needs the written good faith estimate. This case does not have one. If the visit was scheduled and you did not get an estimate, you can ask the provider and you can complain to federal officials. You cannot start the $400 dispute without the estimate.",
          sources: [GFE_RULE, NSA_OVERVIEW],
        });
      } else if (billed === undefined) {
        return { protections, blocked: ["total billed charges"] };
      } else if (billed < estimate + GFE_GAP_CENTS) {
        protections.push({
          id: "gfe-dispute",
          applies: "no",
          title: "Good faith estimate dispute",
          explanation: `The bill is ${formatCents(billed)}. The estimate is ${formatCents(estimate)}. The federal dispute starts when the bill is at least $400 over the estimate. This gap is smaller than that.`,
          sources: [GFE_RULE],
        });
      } else if (!initialBillDate) {
        protections.push({
          id: "gfe-dispute",
          applies: "maybe",
          title: "Good faith estimate dispute",
          explanation: `The bill is at least $400 over the estimate you entered. You must start the dispute within 120 days of the first bill, and the process has a $25 fee. Enter the bill date to check the window. The fee is subtracted from what you owe if you win.`,
          sources: [GFE_RULE, NSA_OVERVIEW],
        });
      } else {
        const elapsed = daysBetween(initialBillDate, input.now);
        const open = elapsed <= GFE_WINDOW_DAYS;
        protections.push({
          id: "gfe-dispute",
          applies: open ? "yes" : "no",
          title: "Good faith estimate dispute",
          explanation: open
            ? `The bill is at least $400 over the estimate, and the first bill date is inside 120 days. You can ask for the federal patient-provider dispute. There is a $25 fee. If you win, the fee comes off the amount you owe. This screen does not file it.`
            : `The bill is at least $400 over the estimate, and the first bill date is more than 120 days before ${input.now}. The federal window looks closed.`,
          sources: [GFE_RULE, NSA_OVERVIEW],
        });
        if (open) {
          deadlines.push({
            id: "gfe-window",
            title: "Good faith estimate dispute deadline",
            dueOn: addDays(initialBillDate, GFE_WINDOW_DAYS),
            reason: "45 CFR 149.620 gives 120 calendar days from the initial bill.",
            sources: [GFE_RULE],
          });
        }
      }

      return { protections, deadlines };
    },
  };
}

function balanceBilling(coverage: string, setting: string | undefined, network: string | undefined): Protection {
  if (setting === "ground_ambulance") {
    return {
      id: "nsa-balance-billing",
      applies: "no",
      title: "Surprise bill protection",
      explanation: "The No Surprises Act generally does not cover a ground ambulance bill. State rules may still apply. This pack does not include those state rules.",
      sources: [NSA_OVERVIEW],
    };
  }
  if (coverage === "self_pay" || coverage === "uninsured") {
    return {
      id: "nsa-balance-billing",
      applies: "no",
      title: "Surprise bill protection",
      explanation:
        "The balance-billing ban is for insured visits. A self-pay visit uses the good faith estimate rules instead, when those rules apply.",
      sources: [NSA_OVERVIEW],
    };
  }
  if (coverage === "medicare" || coverage === "medicaid") {
    return {
      id: "nsa-balance-billing",
      applies: "no",
      title: "Surprise bill protection",
      explanation:
        "This No Surprises Act screen is for commercial insurance. Medicare and Medicaid have their own limits on balance billing. This pack does not apply those program rules.",
      sources: [NSA_OVERVIEW],
    };
  }
  if (setting === "scheduled" && network === "in") {
    return {
      id: "nsa-balance-billing",
      applies: "no",
      title: "Surprise bill protection",
      explanation:
        "You said this was a scheduled in-network visit. The surprise out-of-network ban would not be the issue on those facts. If an out-of-network clinician billed you anyway, change the network answer.",
      sources: [NSA_OVERVIEW],
    };
  }
  return {
    id: "nsa-balance-billing",
    applies: "maybe",
    title: "Surprise bill protection",
    explanation:
      "You may be protected if this was emergency care, or if an out-of-network clinician treated you at an in-network facility. Some non-emergency visits can fall outside the ban when you gave written consent. This case does not have enough to say the ban applies. Ground ambulance rides are generally outside it.",
    sources: [NSA_OVERVIEW],
  };
}

function numberFact(input: { assertions: Assertion[] }, key: string): number | undefined {
  const value = latestAssertion(input.assertions, key)?.value;
  return typeof value === "number" && Number.isInteger(value) ? value : undefined;
}

function stringFact(input: { assertions: Assertion[] }, key: string): string | undefined {
  const value = latestAssertion(input.assertions, key)?.value;
  return typeof value === "string" ? value : undefined;
}

function billedTotal(input: {
  lines: { billedCents?: number }[];
  extractions: { totals?: { billedCents?: number } }[];
}): number | undefined {
  for (const extraction of input.extractions) {
    if (extraction.totals?.billedCents !== undefined) return extraction.totals.billedCents;
  }
  if (input.lines.length > 0 && input.lines.every((line) => line.billedCents !== undefined)) {
    return input.lines.reduce((sum, line) => sum + (line.billedCents ?? 0), 0);
  }
  return undefined;
}
