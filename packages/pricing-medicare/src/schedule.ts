import type { Citation } from "@marshal/records";

export const CMS_PUBLISHER = "Centers for Medicare & Medicaid Services";
/** Wide-gap review fires when billed ≥ this multiple of the local market estimate (Medicare × locality markup). */
export const WIDE_GAP_RATIO = 3;

export type FeeSetting = "non_facility" | "facility";

export type FeeRow = {
  code: string;
  year: number;
  locality: string;
  setting: FeeSetting;
  amountCents: number;
};

export type FeeSchedule = {
  id: string;
  citation: Citation;
  zipToLocality: Record<string, string>;
  /** Multiplier applied to Medicare-shaped amounts to form a typical local market estimate. */
  localityMarkups: Record<string, number>;
  rows: FeeRow[];
};

export type RateMatch = {
  /** Medicare-shaped amount from the fee row. */
  amountCents: number;
  /** Medicare × locality markup (rounded to cents). */
  marketCents: number;
  markupMultiplier: number;
  locality: string;
  year: number;
  matchQuality: "locality_adjusted" | "national_unadjusted";
  limitations: string[];
};

export function lookupRate(
  schedule: FeeSchedule,
  query: { code: string; year: number; zip?: string; setting?: FeeSetting },
): RateMatch | undefined {
  const locality = query.zip ? schedule.zipToLocality[query.zip] : undefined;
  if (locality && query.setting) {
    const row = findRow(schedule, query.code, query.year, locality, query.setting);
    if (row) {
      return withMarkup(schedule, {
        amountCents: row.amountCents,
        locality,
        year: query.year,
        matchQuality: "locality_adjusted",
        limitations: [],
      });
    }
  }
  if (!query.setting) {
    return undefined;
  }
  const national = findRow(schedule, query.code, query.year, "national", query.setting);
  if (!national) return undefined;
  const limitations = ["This is a national figure. A local Medicare rate can differ."];
  if (!locality && query.zip) limitations.push("This ZIP is not in the loaded locality map.");
  if (!query.zip) limitations.push("No ZIP was entered, so the local rate was not used.");
  return withMarkup(schedule, {
    amountCents: national.amountCents,
    locality: "national",
    year: query.year,
    matchQuality: "national_unadjusted",
    limitations,
  });
}

function withMarkup(
  schedule: FeeSchedule,
  base: {
    amountCents: number;
    locality: string;
    year: number;
    matchQuality: "locality_adjusted" | "national_unadjusted";
    limitations: string[];
  },
): RateMatch {
  const markupMultiplier = markupFor(schedule, base.locality);
  const marketCents = Math.round(base.amountCents * markupMultiplier);
  const limitations = [...base.limitations];
  if (markupMultiplier !== 1) {
    const baseLabel = schedule.citation.publisher === CMS_PUBLISHER ? "Medicare" : "the loaded benchmark";
    limitations.push(
      `Typical local estimate is ${baseLabel} × ${formatMarkup(markupMultiplier)} for this locality (synthetic Phase 1 markup).`,
    );
  }
  return {
    amountCents: base.amountCents,
    marketCents,
    markupMultiplier,
    locality: base.locality,
    year: base.year,
    matchQuality: base.matchQuality,
    limitations,
  };
}

function markupFor(schedule: FeeSchedule, locality: string): number {
  const local = schedule.localityMarkups[locality];
  if (local !== undefined && local > 0) return local;
  const national = schedule.localityMarkups.national;
  if (national !== undefined && national > 0) return national;
  return 1;
}

function formatMarkup(value: number): string {
  return Number.isInteger(value) ? String(value) : value.toFixed(1).replace(/\.0$/, "");
}

function findRow(schedule: FeeSchedule, code: string, year: number, locality: string, setting: FeeSetting): FeeRow | undefined {
  return schedule.rows.find((row) => row.code === code && row.year === year && row.locality === locality && row.setting === setting);
}
