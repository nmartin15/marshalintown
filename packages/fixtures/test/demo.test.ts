import { BANNED_REPORT_PATTERN, renderReport } from "@marshal/analyze";
import { loadDemoLibrary } from "../src/index.js";

it("keeps the sample bill's error dollars separate from the benchmark gap", async () => {
  const library = await loadDemoLibrary();
  const caseId = (await library.listCaseIds())[0];
  expect(caseId).toBeTruthy();
  const view = await library.project(caseId!);
  const run = view.runs[0];
  expect(run?.summary.possibleErrorCents).toBe(8_000);
  expect(run?.summary.charityCare?.minimumDiscountPercent).toBe(100);
  expect(run?.findings.some((finding) => finding.category === "duplicate")).toBe(true);
  expect(run?.findings.some((finding) => finding.category === "above_medicare_baseline")).toBe(true);
  expect(run?.protections.some((protection) => protection.id === "nsa-balance-billing" && protection.applies === "maybe")).toBe(true);

  const report = renderReport(view, run!);
  expect(report).not.toMatch(BANNED_REPORT_PATTERN);
  expect(report).toContain("Marshal sample fee schedule");
  expect(report).not.toContain("Medicare lists");
});
