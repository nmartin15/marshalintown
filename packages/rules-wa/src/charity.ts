import { formatCents, type Analyzer, type Citation, type Protection } from "@marshal/records";

export type HospitalTier = "tier1" | "tier2";

export type HospitalDirectory = {
  version: string;
  citation: Citation;
  lookup(hospitalId: string): HospitalTier | undefined;
};

export const FPL_2026: Citation = {
  title: "Annual update of the HHS poverty guidelines",
  publisher: "U.S. Department of Health and Human Services",
  url: "https://www.govinfo.gov/content/pkg/FR-2026-01-15/html/2026-00755.htm",
  version: "2026 poverty guidelines, 91 FR 1797",
  effectiveFrom: "2026-01-13",
};

export const RCW_CHARITY: Citation = {
  title: "Charity care — prohibited and required hospital practices",
  publisher: "Washington State Legislature",
  url: "https://app.leg.wa.gov/RCW/default.aspx?cite=70.170.060",
  version: "RCW 70.170.060",
  effectiveFrom: "2022-07-01",
};

export const DOH_CHARITY: Citation = {
  title: "Hospital patient information and charity care",
  publisher: "Washington State Department of Health",
  url: "https://doh.wa.gov/data-and-statistical-reports/healthcare-washington/hospital-and-patient-data/hospital-patient-information-and-charity-care",
  version: "DOH charity care guidance reviewed 2026-10-31",
  effectiveFrom: "2022-07-01",
};

const FPL_2026_CENTS = [0, 1_596_000, 2_164_000, 2_732_000, 3_300_000, 3_868_000, 4_436_000, 5_004_000, 5_572_000];
const FPL_2026_EXTRA = 568_000;

export function povertyGuidelineCents(year: number, householdSize: number): number | undefined {
  if (year !== 2026 || householdSize < 1) return undefined;
  if (householdSize <= 8) return FPL_2026_CENTS[householdSize];
  return FPL_2026_CENTS[8]! + (householdSize - 8) * FPL_2026_EXTRA;
}

export function charityDiscountPercent(tier: HospitalTier, incomeCents: number, fplCents: number): number {
  if (tier === "tier1") {
    if (upTo(incomeCents, fplCents, 300)) return 100;
    if (upTo(incomeCents, fplCents, 350)) return 75;
    if (upTo(incomeCents, fplCents, 400)) return 50;
    return 0;
  }
  if (upTo(incomeCents, fplCents, 200)) return 100;
  if (upTo(incomeCents, fplCents, 250)) return 75;
  if (upTo(incomeCents, fplCents, 300)) return 50;
  return 0;
}

export function charityCareAnalyzer(directory: HospitalDirectory): Analyzer {
  return {
    id: "wa-charity-care",
    version: "2026.1",
    run(input) {
      const sources = [RCW_CHARITY, DOH_CHARITY, FPL_2026];
      if (input.profile.state && input.profile.state !== "WA") {
        return {
          protections: [
            protection({
              applies: "no",
              explanation: "This pack only covers Washington hospital charity care. The household state on the profile is not Washington.",
              sources,
            }),
          ],
        };
      }

      if (!input.episode.facilityKind) return { blocked: ["whether this is a hospital bill"] };
      if (input.episode.facilityKind !== "hospital") {
        return {
          protections: [
            protection({
              applies: "no",
              explanation:
                "Washington charity care in this pack is a discount on a hospital bill. It does not apply to an office visit or other non-hospital charge.",
              sources: [RCW_CHARITY, DOH_CHARITY],
            }),
          ],
        };
      }

      const missing: string[] = [];
      if (!input.profile.state) missing.push("state");
      if (!input.profile.householdSize) missing.push("household size");
      if (input.profile.annualIncomeCents === undefined) missing.push("annual household income");
      if (!input.episode.serviceStart) missing.push("date of service");
      if (missing.length > 0) return { blocked: missing };

      if (input.episode.serviceStart! < "2022-07-01") {
        return {
          protections: [
            protection({
              applies: "unknown",
              explanation:
                "Care before July 1, 2022 used an older sliding scale. This pack does not turn that older scale into a percent.",
              sources: [RCW_CHARITY],
            }),
          ],
        };
      }

      const year = Number(input.episode.serviceStart!.slice(0, 4));
      const fpl = povertyGuidelineCents(year, input.profile.householdSize!);
      if (!fpl) {
        return {
          protections: [
            protection({
              applies: "unknown",
              explanation: `The poverty guidelines loaded in this pack are for 2026. They were not used for a ${year} date of service.`,
              sources: [FPL_2026, RCW_CHARITY],
            }),
          ],
        };
      }

      const income = input.profile.annualIncomeCents!;
      const tier = input.episode.hospitalId ? directory.lookup(input.episode.hospitalId) : undefined;
      const officialDirectory = directory.citation.publisher.includes("Department of Health");
      const directorySources = tier && !officialDirectory ? [...sources, directory.citation] : sources;
      const owed = patientResponsibility(input.extractions, input.lines);

      if (!tier) {
        const large = charityDiscountPercent("tier1", income, fpl);
        const small = charityDiscountPercent("tier2", income, fpl);
        return {
          protections: [
            protection({
              applies: large === 0 && small === 0 ? "no" : "maybe",
              explanation: unknownTierText(large, small, owed),
              sources: directorySources,
            }),
          ],
        };
      }

      const percent = charityDiscountPercent(tier, income, fpl);
      const tierLabel = tier === "tier1" ? "large-hospital tier" : "smaller-hospital tier";
      const listNote = officialDirectory
        ? ""
        : ` The tier comes from ${directory.citation.title}, not the Department of Health hospital list.`;
      return {
        protections: [
          protection({
            applies: percent === 0 ? "no" : "yes",
            minimumDiscountPercent: percent,
            estimatedDiscountCents: owed === undefined || percent === 0 ? undefined : Math.round((owed * percent) / 100),
            explanation: knownTierText(percent, tierLabel, owed) + listNote,
            sources: directorySources,
          }),
        ],
      };
    },
  };
}

function unknownTierText(large: number, small: number, owed: number | undefined): string {
  const owe = owed === undefined ? "the amount you owe the hospital" : formatCents(owed);
  if (large === 0 && small === 0) {
    return `At the income you entered, Washington does not require a charity care discount. A hospital may still offer one. This is based on ${owe} only when that amount is your patient responsibility. The hospital decides.`;
  }
  return `The hospital is not on the loaded tier list, so both Washington tiers are shown. A large hospital's minimum is ${large}% of ${owe}. A smaller hospital's minimum is ${small}%. ${assetSentence(Math.min(large, small))} You still have to apply. The hospital checks the income and decides.`;
}

function knownTierText(percent: number, tierLabel: string, owed: number | undefined): string {
  if (percent === 0) {
    return `At the income you entered, a ${tierLabel} hospital is not required to discount this bill. It may still offer help. Ask for the application.`;
  }
  const owe = owed === undefined ? "the amount you owe the hospital. This document does not show that amount" : formatCents(owed);
  const estimate = owed === undefined ? "" : ` That comes to about ${formatCents(Math.round((owed * percent) / 100))}.`;
  return `Based on the income and household size you entered, a ${tierLabel} hospital must discount at least ${percent}% of ${owe}.${estimate} ${assetSentence(percent)} This is for medically necessary hospital care after insurance. You still apply, and the hospital checks the income.`.replace(/\s+/g, " ");
}

function assetSentence(percent: number): string {
  if (percent === 100 || percent === 0) return "This income band does not use the asset reduction in the statute.";
  return "In this income band the hospital may lower the discount because of assets, if its public policy says how.";
}

function patientResponsibility(
  extractions: { totals?: { patientResponsibilityCents?: number } }[],
  lines: { patientResponsibilityCents?: number }[],
): number | undefined {
  if (lines.length > 0 && lines.every((line) => line.patientResponsibilityCents !== undefined)) {
    return lines.reduce((sum, line) => sum + (line.patientResponsibilityCents ?? 0), 0);
  }
  for (const extraction of extractions) {
    if (extraction.totals?.patientResponsibilityCents !== undefined) return extraction.totals.patientResponsibilityCents;
  }
  return undefined;
}

function protection(input: Omit<Protection, "id" | "title"> & { title?: string }): Protection {
  return {
    id: "wa-charity-care",
    title: input.title ?? "Washington charity care",
    applies: input.applies,
    explanation: input.explanation,
    minimumDiscountPercent: input.minimumDiscountPercent,
    estimatedDiscountCents: input.estimatedDiscountCents,
    sources: input.sources,
  };
}

function upTo(incomeCents: number, fplCents: number, percent: number): boolean {
  return incomeCents * 100 <= fplCents * percent;
}
