import type { Citation } from "@marshal/records";

export const CMS_PUBLISHER = "Centers for Medicare & Medicaid Services";
export const WIDE_GAP_RATIO = 6;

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
  rows: FeeRow[];
};

export type RateMatch = {
  amountCents: number;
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
      return {
        amountCents: row.amountCents,
        locality,
        year: query.year,
        matchQuality: "locality_adjusted",
        limitations: [],
      };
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
  return {
    amountCents: national.amountCents,
    locality: "national",
    year: query.year,
    matchQuality: "national_unadjusted",
    limitations,
  };
}

function findRow(schedule: FeeSchedule, code: string, year: number, locality: string, setting: FeeSetting): FeeRow | undefined {
  return schedule.rows.find((row) => row.code === code && row.year === year && row.locality === locality && row.setting === setting);
}
