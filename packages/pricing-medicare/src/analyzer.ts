import { fieldConfidence, formatCents, type Analyzer, type Benchmark, type Finding } from "@marshal/records";
import { CMS_PUBLISHER, lookupRate, WIDE_GAP_RATIO, type FeeSchedule, type FeeSetting } from "./schedule.js";

export function medicareAnalyzer(schedule: FeeSchedule): Analyzer {
  return {
    id: "medicare-pfs",
    version: schedule.id,
    run(input) {
      const setting = settingFromFacility(input.episode.facilityKind);
      const year = yearFrom(input.episode.serviceStart);
      const benchmarks: Benchmark[] = [];
      const findings: Finding[] = [];
      const rateName = schedule.citation.publisher === CMS_PUBLISHER ? "Medicare" : "the loaded benchmark";

      for (const line of input.lines) {
        if (!line.code) {
          benchmarks.push({
            lineId: line.id,
            status: "not_applicable",
            matchQuality: "none",
            limitations: ["This line has no printed code, so it was not compared."],
            source: schedule.citation,
          });
          continue;
        }
        if (fieldConfidence(line, "billedCents") === "low" || fieldConfidence(line, "code") === "low") {
          benchmarks.push({
            lineId: line.id,
            status: "not_applicable",
            schedule: "medicare_pfs",
            year,
            matchQuality: "none",
            limitations: ["A number or a code on this line was hard to read, so it was not compared."],
            source: schedule.citation,
          });
          continue;
        }
        if (!year || !setting) {
          benchmarks.push({
            lineId: line.id,
            status: "not_applicable",
            schedule: "medicare_pfs",
            matchQuality: "none",
            limitations: [
              !year ? "The date of service is missing, so no fee-schedule year was selected." : "",
              !setting ? "The care setting is missing, so a facility rate and an office rate were not guessed." : "",
            ].filter(Boolean),
            source: schedule.citation,
          });
          continue;
        }
        const match = lookupRate(schedule, { code: line.code.value, year, zip: input.episode.zip, setting });
        if (!match || line.billedCents === undefined) {
          benchmarks.push({
            lineId: line.id,
            status: "unmatched",
            schedule: "medicare_pfs",
            year,
            matchQuality: "none",
            limitations: [
              match ? "The billed amount is missing." : `Code ${line.code.value} is not in ${schedule.citation.title}.`,
            ],
            source: schedule.citation,
          });
          continue;
        }
        const ratio = Math.round((line.billedCents / match.amountCents) * 100) / 100;
        benchmarks.push({
          lineId: line.id,
          status: "matched",
          schedule: "medicare_pfs",
          locality: match.locality,
          year,
          medicareCents: match.amountCents,
          billedToMedicare: ratio,
          matchQuality: match.matchQuality,
          limitations: match.limitations,
          source: schedule.citation,
        });
        if (match.matchQuality === "locality_adjusted" && ratio >= WIDE_GAP_RATIO) {
          findings.push({
            id: `wide-gap-${line.id}`,
            severity: "review",
            category: "above_medicare_baseline",
            lineIds: [line.id],
            title: `This charge is ${ratio} times ${rateName}.`,
            explanation: `The bill asks for ${formatCents(line.billedCents)}. ${sentenceCase(rateName)} lists ${formatCents(match.amountCents)} for code ${line.code.value} in your area. Hospital list prices are often far above a public rate. This gap is not, by itself, proof of a billing error. Ask the provider for the contracted rate or the discount.`,
            confidence: "medium",
            confidenceReason: "The code, year, ZIP, and care setting matched a row in the loaded file. The file may not be your insurer's contract.",
            evidence: [
              { label: "Billed", value: formatCents(line.billedCents) },
              { label: "Benchmark", value: formatCents(match.amountCents) },
              { label: "File", value: `${schedule.citation.title} ${schedule.citation.version}` },
            ],
            supportsActions: ["dispute_provider_bill"],
            sources: [schedule.citation],
          });
        }
      }
      return { benchmarks, findings };
    },
  };
}

function settingFromFacility(kind: string | undefined): FeeSetting | undefined {
  if (kind === "hospital") return "facility";
  if (kind === "office") return "non_facility";
  return undefined;
}

function sentenceCase(value: string): string {
  return value.charAt(0).toUpperCase() + value.slice(1);
}

function yearFrom(serviceStart: string | undefined): number | undefined {
  if (!serviceStart || !/^\d{4}-\d{2}-\d{2}$/.test(serviceStart)) return undefined;
  return Number(serviceStart.slice(0, 4));
}
