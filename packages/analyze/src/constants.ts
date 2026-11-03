export const DISCLAIMER =
  "This report helps you understand a bill and prepare questions. It is not legal, medical, or financial advice. You decide what to do next.";

export const BANNED_REPORT_PATTERN = /overcharg|\billegal\b/i;

export const ACTION_TEXT = {
  request_itemized_bill: {
    title: "Ask for an itemized bill",
    detail: "Ask the provider for every charge on its own line, with the code, the date, and the amount.",
  },
  request_charity_care: {
    title: "Ask the hospital about charity care",
    detail: "Ask for the charity care application. The hospital checks income. This screen is not an approval.",
  },
  dispute_provider_bill: {
    title: "Question a charge with the provider",
    detail: "Ask the billing office about the charge, and keep a copy of what you sent.",
  },
  appeal_insurer_denial: {
    title: "Appeal a denial with the insurer",
    detail: "An appeal needs the denial reason and the deadline. Those are not on this case yet.",
  },
  nsa_complaint: {
    title: "Ask about a surprise bill",
    detail: "Federal surprise-bill rules depend on the kind of visit and the network. Confirm the facts before you file.",
  },
  gfe_dispute: {
    title: "Compare the bill with your good faith estimate",
    detail: "If you did not use insurance, a bill at least $400 over the estimate may qualify for a federal dispute.",
  },
} as const;

export const LETTERS_READY = new Set<keyof typeof ACTION_TEXT>([
  "request_itemized_bill",
  "request_charity_care",
  "dispute_provider_bill",
]);
