import { formatCents, type CaseView, type Finding, type ResolvedLine } from "@marshal/records";

export type LetterDraft = {
  missingFacts: string[];
  body?: string;
};

export function itemizedBillLetter(view: CaseView, today: string): LetterDraft {
  const missingFacts: string[] = [];
  if (!view.episode.providerName && !view.episode.facilityName) missingFacts.push("provider name");
  if (missingFacts.length > 0) return { missingFacts };
  const who = view.episode.providerName ?? view.episode.facilityName;
  const dates = view.episode.serviceStart
    ? view.episode.serviceEnd && view.episode.serviceEnd !== view.episode.serviceStart
      ? `${view.episode.serviceStart} to ${view.episode.serviceEnd}`
      : view.episode.serviceStart
    : "the dates on my bill";
  const account = view.episode.accountRef ?? "the account number on the bill I received";
  return {
    missingFacts,
    body: `${today.slice(0, 10)}

Billing department
${who}

Hello,

Please send me an itemized bill for my care. Please list every charge on its own line. Each line should show the date, the procedure code, the units, and the charge.

Account: ${account}
Dates of service: ${dates}

Please also send the explanation of benefits if you have it. I will write my name and address on this letter before I send it.

Thank you.`,
  };
}

export function charityCareLetter(view: CaseView, today: string): LetterDraft {
  const missingFacts: string[] = [];
  if (view.profile.state !== "WA") missingFacts.push("a Washington address");
  if (view.episode.facilityKind !== "hospital") missingFacts.push("confirmation this is a hospital bill");
  if (!view.episode.facilityName && !view.episode.providerName) missingFacts.push("hospital name");
  if (!view.profile.householdSize) missingFacts.push("household size");
  if (missingFacts.length > 0) return { missingFacts };

  const hospital = view.episode.facilityName ?? view.episode.providerName;
  const dates = view.episode.serviceStart ?? "the date on my bill";
  const account = view.episode.accountRef ? `Account: ${view.episode.accountRef}\n` : "";
  return {
    missingFacts,
    body: `${today.slice(0, 10)}

Charity care office
${hospital}

Hello,

Please send me your charity care application and the income rules for my household. I was treated at your hospital on ${dates}.
${account}There are ${view.profile.householdSize} people in my household. I live in Washington.

I will write my name and address on this letter before I send it.

Thank you.`,
  };
}

export function disputeProviderLetter(view: CaseView, today: string): LetterDraft {
  const missingFacts: string[] = [];
  if (!view.episode.providerName && !view.episode.facilityName) missingFacts.push("provider name");
  const findings = disputeFindings(view);
  if (findings.length === 0) missingFacts.push("a charge these checks can ask about");
  if (missingFacts.length > 0) return { missingFacts };

  const who = view.episode.providerName ?? view.episode.facilityName;
  const asks = findings.map((finding, index) => `${index + 1}. ${askFor(finding, linesFor(view, finding))}`).join("\n\n");
  return {
    missingFacts,
    body: `${today.slice(0, 10)}

Billing department
${who}

Hello,

Please review these items on my bill.
${accountBlock(view)}
${asks}

I will write my name and address on this letter before I send it.

Thank you.`,
  };
}

export function callCard(view: CaseView, today: string): LetterDraft {
  const missingFacts: string[] = [];
  if (!view.episode.providerName && !view.episode.facilityName) missingFacts.push("provider name");
  const findings = disputeFindings(view);
  if (findings.length === 0) missingFacts.push("a charge these checks can ask about");
  if (missingFacts.length > 0) return { missingFacts };

  const who = view.episode.providerName ?? view.episode.facilityName;
  const asks = findings.map((finding, index) => `${index + 1}. ${callLine(finding, linesFor(view, finding))}`).join("\n");
  return {
    missingFacts,
    body: `${today.slice(0, 10)}
${who}
${accountBlock(view)}
Have the bill in front of you.

${asks}

You decide what to say. This is not legal, medical, or financial advice.`,
  };
}

function disputeFindings(view: CaseView): Finding[] {
  const run = view.runs.at(-1);
  if (!run) return [];
  const supported = run.findings.filter((finding) => finding.supportsActions.includes("dispute_provider_bill"));
  return [
    ...supported.filter((finding) => finding.severity === "likely_error"),
    ...supported.filter((finding) => finding.severity !== "likely_error"),
  ];
}

function linesFor(view: CaseView, finding: Finding): ResolvedLine[] {
  return finding.lineIds.flatMap((id) => {
    const line = view.lines.find((item) => item.id === id);
    return line ? [line] : [];
  });
}

function askFor(finding: Finding, lines: ResolvedLine[]): string {
  const listed = lines.map(lineSentence).join("\n");
  if (finding.category === "duplicate" && finding.severity === "likely_error") {
    const extra =
      finding.possibleErrorCents !== undefined
        ? ` If one of them is a copy, please remove the extra ${formatCents(finding.possibleErrorCents)}.`
        : "";
    return `${finding.title}\n${listed}\nPlease tell me if one of these lines is a copy.${extra}`;
  }
  if (finding.category === "duplicate") {
    return `${finding.title}\n${listed}\nPlease read these lines back from the page. I am not asking you to remove a charge until that is confirmed.`;
  }
  if (finding.category === "math") return finding.explanation;
  if (finding.category === "above_medicare_baseline") return `${listed}\n${finding.explanation}`;
  return `${finding.title}\n${listed}\n${finding.explanation}`.trim();
}

function callLine(finding: Finding, lines: ResolvedLine[]): string {
  const listed = lines.map(lineSentence).join(" ");
  if (finding.category === "duplicate" && finding.severity === "likely_error") {
    const extra =
      finding.possibleErrorCents !== undefined ? ` The extra charge is ${formatCents(finding.possibleErrorCents)}.` : "";
    return `${listed} Ask if one line is a copy.${extra}`;
  }
  if (finding.category === "duplicate") {
    return `${listed} Ask them to read these lines back. Do not ask them to remove a charge until the page is clear.`;
  }
  if (finding.category === "math") return "The lines do not add up to the printed total. Ask which number is right.";
  if (finding.category === "above_medicare_baseline") {
    return `${listed} ${finding.title} Ask for the contracted rate or the discount. A higher list price is not, by itself, proof of a billing error.`;
  }
  return `${listed} ${finding.title}`;
}

function lineSentence(line: ResolvedLine): string {
  const code = line.code ? `code ${line.code.value}` : "no code printed";
  const date = line.dateOfService ?? "date not printed";
  const amount = line.billedCents === undefined ? "amount not printed" : formatCents(line.billedCents);
  return `Line ${line.lineNumber}, ${date}, ${code}, ${amount}.`;
}

function accountBlock(view: CaseView): string {
  const account = view.episode.accountRef ?? "the account number on the bill I received";
  const dates = view.episode.serviceStart ?? "the dates on my bill";
  return `Account: ${account}\nDates of service: ${dates}`;
}
