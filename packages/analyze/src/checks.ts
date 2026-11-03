import { fieldConfidence, type Analyzer, type AnalyzerOutput, type Finding, type ResolvedLine } from "@marshal/records";

const DISTINGUISHING = new Set(["26", "TC", "LT", "RT", "50", "59", "XE", "XS", "XP", "XU"]);

export function duplicateAnalyzer(): Analyzer {
  return {
    id: "duplicates",
    version: "1",
    run(input): AnalyzerOutput {
      const groups = new Map<string, ResolvedLine[]>();
      for (const line of input.lines) {
        if (!line.code || !line.dateOfService) continue;
        const key = [line.code.system, line.code.value, line.dateOfService, modifierKey(line)].join("|");
        groups.set(key, [...(groups.get(key) ?? []), line]);
      }
      const findings: Finding[] = [];
      for (const group of groups.values()) {
        if (group.length < 2) continue;
        const ordered = [...group].sort((left, right) => left.lineNumber - right.lineNumber);
        const extra = ordered.slice(1);
        const dollars = extra.every((line) => line.billedCents !== undefined)
          ? extra.reduce((sum, line) => sum + (line.billedCents ?? 0), 0)
          : undefined;
        const unsure = ordered.some(
          (line) =>
            fieldConfidence(line, "code") === "low" ||
            fieldConfidence(line, "dateOfService") === "low" ||
            fieldConfidence(line, "billedCents") === "low",
        );
        const code = ordered[0]?.code?.value ?? "this code";
        findings.push({
          id: `duplicate-${ordered.map((line) => line.id).join("-")}`,
          severity: unsure ? "review" : "likely_error",
          category: "duplicate",
          lineIds: ordered.map((line) => line.id),
          title: `Code ${code} appears more than once on the same day.`,
          explanation: unsure
            ? "The same code, date, and modifiers appear more than once, but one of those reads was uncertain. Check the page before treating this as a billing error."
            : "The same code, date, and modifiers were billed more than once. Ask the provider if one of these lines is a copy. A repeated charge can be a billing error.",
          confidence: unsure ? "low" : "high",
          confidenceReason: unsure
            ? "One of these lines was hard to read, so the repeated charge is not counted as an error."
            : "The code, date, and distinguishing modifiers match.",
          evidence: ordered.map((line) => ({
            label: `Line ${line.lineNumber}`,
            value: line.billedCents === undefined ? code : `${code} for ${cents(line.billedCents)}`,
          })),
          possibleErrorCents: unsure ? undefined : dollars,
          supportsActions: ["dispute_provider_bill"],
          sources: [],
        });
      }
      return { findings };
    },
  };
}

export function mathAnalyzer(): Analyzer {
  return {
    id: "math",
    version: "1",
    run(input): AnalyzerOutput {
      const findings: Finding[] = [];
      for (const extraction of input.extractions) {
        const expected = extraction.totals?.billedCents;
        if (expected === undefined) continue;
        const totalRead = extraction.header?.find((item) => item.field === "totalBilled");
        if (totalRead?.confidence === "low") continue;
        const lines = input.lines.filter((line) => line.documentId === extraction.documentId);
        if (lines.length === 0 || lines.some((line) => line.billedCents === undefined)) continue;
        if (lines.some((line) => fieldConfidence(line, "billedCents") === "low")) continue;
        const actual = lines.reduce((sum, line) => sum + (line.billedCents ?? 0), 0);
        if (actual === expected) continue;
        findings.push({
          id: `math-${extraction.id}`,
          severity: "likely_error",
          category: "math",
          lineIds: lines.map((line) => line.id),
          title: "The line charges do not add up to the total.",
          explanation: `The lines add up to ${cents(actual)}. The document total is ${cents(expected)}. Ask the provider which number is right.`,
          confidence: "high",
          confidenceReason: "Both numbers are printed on the document, and they differ.",
          evidence: [
            { label: "Lines", value: cents(actual) },
            { label: "Document total", value: cents(expected) },
          ],
          supportsActions: ["dispute_provider_bill"],
          sources: [],
        });
      }
      return { findings };
    },
  };
}

export function itemizedBillAnalyzer(): Analyzer {
  return {
    id: "itemized-bill",
    version: "1",
    run(input): AnalyzerOutput {
      const findings: Finding[] = [];
      const hasItemized = input.documents.some((document) => document.kind === "itemized_bill" || document.kind === "eob");
      const hasSummary = input.documents.some((document) => document.kind === "summary_bill");
      if (hasSummary && !hasItemized) {
        findings.push({
          id: "needs-itemized-bill",
          severity: "review",
          category: "needs_itemized_bill",
          lineIds: [],
          title: "This is a summary bill.",
          explanation:
            "A summary bill does not show each code and charge. Ask for an itemized bill before you decide a charge is wrong. Prices cannot be compared until the codes are printed.",
          confidence: "high",
          confidenceReason: "The document was marked as a summary bill, and no itemized bill is in the case.",
          evidence: [],
          supportsActions: ["request_itemized_bill"],
          sources: [],
        });
      }
      const missingCodes = input.lines.filter((line) => !line.code);
      if (missingCodes.length > 0) {
        findings.push({
          id: "missing-codes",
          severity: "review",
          category: "needs_itemized_bill",
          lineIds: missingCodes.map((line) => line.id),
          title: "Some lines have no code.",
          explanation: "Marshal compares a price only when the code is printed on the bill. Ask the provider for the missing codes.",
          confidence: "high",
          confidenceReason: "Those lines have no procedure code.",
          evidence: missingCodes.map((line) => ({
            label: `Line ${line.lineNumber}`,
            value: line.descriptionFromBill ?? "No description",
          })),
          supportsActions: ["request_itemized_bill"],
          sources: [],
        });
      }
      return { findings };
    },
  };
}

export function confidenceAnalyzer(): Analyzer {
  return {
    id: "extraction-confidence",
    version: "1",
    run(input): AnalyzerOutput {
      const low = input.lines.filter(
        (line) => line.confidence === "low" || line.reads?.some((read) => read.confidence === "low") === true,
      );
      if (low.length === 0) return {};
      return {
        findings: [
          {
            id: "low-confidence-lines",
            severity: "review",
            category: "extraction_confidence",
            lineIds: low.map((line) => line.id),
            title: "Check these lines against the page.",
            explanation: "The reading of these lines was uncertain. Compare them to the bill before you rely on them.",
            confidence: "low",
            confidenceReason: "The extractor marked the line as low confidence.",
            evidence: low.map((line) => ({
              label: `Line ${line.lineNumber}`,
              value: line.descriptionFromBill ?? line.code?.value ?? "Unclear line",
            })),
            supportsActions: [],
            sources: [],
          },
        ],
      };
    },
  };
}

function modifierKey(line: ResolvedLine): string {
  return (line.code?.modifiers ?? [])
    .map((modifier) => modifier.toUpperCase())
    .filter((modifier) => DISTINGUISHING.has(modifier))
    .sort()
    .join(",");
}

function cents(value: number): string {
  const dollars = Math.floor(Math.abs(value) / 100);
  const remainder = Math.abs(value) % 100;
  return `$${dollars.toLocaleString("en-US")}.${String(remainder).padStart(2, "0")}`;
}
