import type { AnalysisInput, AnalysisRunDraft, Analyzer, CaseView, Library } from "@marshal/records";

export function runAnalyzers(view: CaseView, analyzers: Analyzer[], today: string): AnalysisRunDraft {
  const input: AnalysisInput = { ...view, now: today.slice(0, 10) };
  const draft: AnalysisRunDraft = {
    analyzerVersions: [],
    findings: [],
    benchmarks: [],
    protections: [],
    deadlines: [],
    blocked: [],
    summary: {
      billedCents: billedTotal(view),
      amountDueCents: amountDue(view),
      possibleErrorCents: 0,
    },
  };

  for (const analyzer of analyzers) {
    draft.analyzerVersions.push({ id: analyzer.id, version: analyzer.version });
    const output = analyzer.run(input);
    draft.findings.push(...(output.findings ?? []));
    draft.benchmarks.push(...(output.benchmarks ?? []));
    draft.protections.push(...(output.protections ?? []));
    draft.deadlines.push(...(output.deadlines ?? []));
    if (output.blocked && output.blocked.length > 0) {
      draft.blocked.push({ analyzerId: analyzer.id, missingFacts: output.blocked });
    }
  }

  draft.summary.possibleErrorCents = draft.findings.reduce(
    (sum, finding) => sum + (finding.possibleErrorCents ?? 0),
    0,
  );
  const charity = draft.protections.find((protection) => protection.id === "wa-charity-care");
  if (charity) {
    draft.summary.charityCare = {
      applies: charity.applies,
      minimumDiscountPercent: charity.minimumDiscountPercent,
      estimatedDiscountCents: charity.estimatedDiscountCents,
      reason: charity.explanation,
    };
  }
  return draft;
}

export async function analyzeCase(
  library: Library,
  caseId: string,
  analyzers: Analyzer[],
  today = new Date().toISOString(),
) {
  const view = await library.project(caseId);
  return library.saveRun(caseId, runAnalyzers(view, analyzers, today));
}

function billedTotal(view: CaseView): number | undefined {
  if (view.lines.length > 0 && view.lines.every((line) => line.billedCents !== undefined)) {
    return view.lines.reduce((sum, line) => sum + (line.billedCents ?? 0), 0);
  }
  const totals = view.extractions.map((extraction) => extraction.totals?.billedCents).filter((value) => value !== undefined);
  if (totals.length === 0) return undefined;
  return totals.reduce((sum, value) => sum + value, 0);
}

function amountDue(view: CaseView): number | undefined {
  for (const extraction of view.extractions) {
    if (extraction.totals?.amountDueCents !== undefined) return extraction.totals.amountDueCents;
    if (extraction.totals?.patientResponsibilityCents !== undefined) return extraction.totals.patientResponsibilityCents;
  }
  return undefined;
}
