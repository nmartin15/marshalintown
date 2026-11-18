import { formatCents, type AnalysisRun, type Benchmark, type CaseView } from "@marshal/records";
import { ACTION_TEXT, DISCLAIMER, LETTERS_READY } from "./constants.js";

const CMS = "Centers for Medicare & Medicaid Services";

export function renderReport(view: CaseView, run: AnalysisRun): string {
  const sections = [DISCLAIMER, "", "Summary", summaryText(run), "", "Line by line", ...lineText(view, run)];
  sections.push("", "Flags");
  if (run.findings.length === 0) sections.push("No billing errors were found in the checks that ran.");
  for (const finding of run.findings) {
    sections.push(finding.title, finding.explanation, `Confidence: ${finding.confidence}. ${finding.confidenceReason}`);
  }
  sections.push("", "Your protections");
  if (run.protections.length === 0) sections.push("No protection screen has run yet.");
  for (const protection of run.protections) {
    sections.push(`${protection.title}: ${protection.applies}.`, protection.explanation);
  }
  if (run.blocked.length > 0) {
    sections.push("", "Still needed");
    for (const block of run.blocked) sections.push(`${block.analyzerId}: ${block.missingFacts.join(", ")}.`);
  }
  sections.push("", "Next steps");
  const kinds = [...new Set(run.findings.flatMap((finding) => finding.supportsActions))];
  if (kinds.length === 0) sections.push("No letter is suggested by these checks.");
  for (const kind of kinds) {
    const copy = ACTION_TEXT[kind];
    const ready = LETTERS_READY.has(kind) ? "A letter is ready for you to review." : "The ready-to-send letter for this step is not built yet.";
    sections.push(copy.title, copy.detail, ready);
  }
  const sources = new Map<string, string>();
  for (const benchmark of run.benchmarks) {
    if (benchmark.source) sources.set(benchmark.source.version, `${benchmark.source.title} (${benchmark.source.publisher}, ${benchmark.source.version})`);
  }
  for (const protection of run.protections) {
    for (const source of protection.sources) sources.set(source.version, `${source.title} (${source.publisher}, ${source.version})`);
  }
  sections.push("", "Sources");
  if (sources.size === 0) sections.push("These checks did not cite an outside price file or statute.");
  for (const source of sources.values()) sections.push(source);
  return sections.join("\n");
}

function summaryText(run: AnalysisRun): string {
  const lines = [
    run.summary.billedCents === undefined ? "Billed: not shown." : `Billed: ${formatCents(run.summary.billedCents)}.`,
    run.summary.amountDueCents === undefined
      ? "Amount due on this document: not shown."
      : `Amount due on this document: ${formatCents(run.summary.amountDueCents)}.`,
    `Possible billing errors: ${formatCents(run.summary.possibleErrorCents)}.`,
  ];
  if (run.summary.charityCare) lines.push(`Charity care screen: ${run.summary.charityCare.reason}`);
  if (run.benchmarks.some((benchmark) => benchmark.status === "matched" && benchmark.source?.publisher !== CMS)) {
    lines.push("A price comparison below uses a loaded benchmark file. Read the source name before you treat it as Medicare.");
  }
  return lines.join("\n");
}

function lineText(view: CaseView, run: AnalysisRun): string[] {
  if (view.lines.length === 0) return ["No lines have been read yet."];
  return view.lines.flatMap((line) => {
    const benchmark = run.benchmarks.find((item) => item.lineId === line.id);
    const name = line.descriptionFromBill ?? "A charge";
    const code = line.code ? ` Code ${line.code.value}.` : "";
    const amount = line.billedCents === undefined ? "" : ` Billed ${formatCents(line.billedCents)}.`;
    return [`Line ${line.lineNumber}: ${name}.${code}${amount}`, benchmark ? benchmarkSentence(benchmark) : "No benchmark was checked for this line."];
  });
}

function benchmarkSentence(benchmark: Benchmark): string {
  if (benchmark.status !== "matched" || benchmark.medicareCents === undefined) {
    return benchmark.limitations[0] ?? "No matching rate was found in the loaded file.";
  }
  const who = benchmark.source?.publisher === CMS ? "Medicare" : "The loaded benchmark";
  const where = benchmark.matchQuality === "locality_adjusted" ? "for your area" : "as a national figure";
  const baseline = `${who} lists ${formatCents(benchmark.medicareCents)} ${where}`;
  const market =
    benchmark.marketCents !== undefined && benchmark.markupMultiplier !== undefined && benchmark.markupMultiplier !== 1
      ? ` Typical local estimate (×${formatMarkup(benchmark.markupMultiplier)}) is ${formatCents(benchmark.marketCents)}.`
      : "";
  return `${baseline}.${market} Source: ${benchmark.source?.title ?? "unknown"}, ${benchmark.source?.version ?? "unknown"}.`;
}

function formatMarkup(value: number): string {
  return Number.isInteger(value) ? String(value) : value.toFixed(1).replace(/\.0$/, "");
}
