import type { CaseView } from "@marshal/records";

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
