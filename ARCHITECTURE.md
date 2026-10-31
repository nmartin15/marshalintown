# Marshal architecture

Marshal helps a patient understand a medical bill, see how it compares with public prices, and prepare the next letter. The patient keeps the record. Marshal does not hold it.

Version 1 of this document. It replaces the 0.1 outline. The archive format and the command list are the stable core. Screens, model vendors, and price files plug into them.

## What the patient is keeping

The product is a local archive of a billing dispute, not a one-time report and not a clinical chart.

A case can collect, over time:

- photos and PDFs of summary bills, itemized bills, explanations of benefits, estimates, and denials
- extractions, each tied to the page they came from
- corrections the patient makes, which outrank the model
- facts the patient states, such as household income, coverage, and a good faith estimate
- analysis runs, stamped with the rule pack and price file that produced them
- letters, including edits, and whether a letter was exported or sent
- a log of anything that left the device

A later explanation of benefits attaches to the same case. A later fee schedule produces a new run. A letter that was already sent keeps pointing at the run it was written from.

Clinical notes, medications, and a full health record are out of scope. A medical-record request is a future letter. The file it returns can be stored here as evidence.

## Archive format

An archive is a set of files the patient can export, move, and open in another copy of Marshal. Schema version is `1`.

```text
manifest.json
profile.json
activity.jsonl
cases/{caseId}/case.json
cases/{caseId}/documents/{documentId}.json
cases/{caseId}/blobs/{documentId}
cases/{caseId}/extractions/{extractionId}.json
cases/{caseId}/corrections.json
cases/{caseId}/assertions.json
cases/{caseId}/runs/{runId}.json
cases/{caseId}/actions/{actionId}.json
cases/{caseId}/jobs.json
cases/{caseId}/disclosures.json
```

`manifest.json` holds `schemaVersion`, an id, and `createdAt`. Opening a newer schema version fails until a migration exists. Migrations ship with the library. Old archives keep opening.

The portable export is one JSON bundle:

- `encryption: "none"` wraps the file map directly. Fixtures and tests use this.
- `encryption: "passphrase-aes-gcm-v1"` wraps the file map with PBKDF2-SHA-256 and AES-GCM. The patient chooses the passphrase. Marshal cannot recover it.

The live app may also rely on the phone's file encryption later. The export passphrase is what makes a copy survivable on storage the patient controls. Activity entries record command names and ids. They do not contain document bytes, line text, or dollar amounts.

Money is integer cents. Dates of service are `YYYY-MM-DD`.

## Commands

Clients and tests talk to the library, not to files.

- `createLibrary` / `openLibrary`
- `setProfile` for household size, income, state, and coverage
- `addDocument` saves the original bytes before any model runs
- `updateEpisode` for provider, payer, ZIP, facility, and how the care was delivered
- `saveExtraction` adds an extraction and does not delete the previous one
- `correctLine` overrides a field on a line
- `assertFact` stores a patient-stated fact such as a good faith estimate
- `saveRun` stores one analysis run
- `saveAction` / `reviseAction` / `markActionExported` / `markActionSent`
- `recordDisclosure` logs a model call that left the device
- `exportBundle` / `importBundle`
- `deleteCase` / `deleteLibrary`

Line ids are `{documentId}:L{lineNumber}`. A re-extraction of the same document keeps corrections when the line numbers still match. A sent letter cannot be edited.

Coverage is one of `self_pay`, `uninsured`, `medicare`, `medicaid`, `fully_insured`, `self_funded`, or `unknown`. Appeals later depend on that distinction.

## What happens after a photo

The slots below exist in the format now. The first build fills only some of them.

1. Save the original.
2. Classify the document.
3. Attach it to a case, or open one.
4. Extract lines with provenance. The patient can correct them.
5. Match a bill line to an explanation-of-benefits line. The field exists as a future assertion. The matcher is not built yet.
6. Run analyzers. Each one returns findings, benchmarks, protections, deadlines, or the facts it still needs.
7. Offer a next step only when the facts support it. A summary bill can request an itemized bill. It cannot draft an insurer appeal.
8. Draft a letter from one run. Keep the patient's edits.
9. Record a deadline and file the response back into the case.

Action kinds reserved now:

| Kind | First build |
| --- | --- |
| `request_itemized_bill` | Letter |
| `request_charity_care` | Letter asking for the hospital's application |
| `dispute_provider_bill` | Named only |
| `appeal_insurer_denial` | Named only |
| `nsa_complaint` | Named only |
| `gfe_dispute` | Named only |

An action kind that has no letter yet still appears as a next step. The app says the letter is not ready. It does not invent one.

## Analyzers

An analyzer is a pure function of a case view plus a clock. It does not read the network and it does not call a model.

Built now:

- missing itemized bill, and lines with no printed code
- low-confidence extraction lines
- duplicate codes on the same day, unless a modifier such as 26 and TC separates them
- totals that do not match the lines
- Medicare Physician Fee Schedule comparison, when a fee file is loaded
- Washington charity care screening
- No Surprises Act screening

A finding has a severity (`info`, `review`, `likely_error`), a confidence, evidence, citations, and the action kinds it supports. `possibleErrorCents` is set only for a concrete billing error such as a duplicate line. A gap versus Medicare is not an error dollar. Charity care is not an error dollar.

The wide-gap review fires only when the billed amount is at least six times a locality-adjusted rate and the care setting was provided. A national rate is shown and does not raise that flag. Six is a named constant. A sample fee file must be labeled as a sample. The report uses the word Medicare for a rate only when the file's publisher is the Centers for Medicare & Medicaid Services.

Washington charity care follows RCW 70.170.060 for dates of service on or after July 1, 2022. The discount applies to the patient-responsibility portion of a hospital bill. The 2026 HHS poverty guidelines are the loaded income table. Another year, an unknown hospital tier, or a non-hospital bill does not receive a guessed result. Partial discounts mention that a hospital may consider assets. The hospital still decides.

The federal screening can return yes for the good faith estimate dollar test when the entered facts meet 45 CFR 149.620, including the $400 gap and the 120-day window. Balance-billing protection stays yes only when the answers support it, and otherwise stays maybe or no. Ground ambulance is reported as outside that protection.

Text extraction of a simple fixture bill is built. Photo and PDF reading through a model is a port, not a built client. A model call has to go through `recordDisclosure` first.

## Honesty rules

- Do not write "overcharged," "you were overcharged," or "illegal" in a report or letter.
- Do not infer a procedure code that is not printed.
- Do not ship AMA CPT descriptors or NUBC revenue-code descriptors. Paraphrase the words printed on the bill. HCPCS Level II and other CMS text may be stored with a citation when a later pack adds them.
- Every benchmark and protection shows its source and version.
- The report says it is educational and is not legal, medical, or financial advice.

## Apps

`packages/records` is plain TypeScript. It does not import React, the DOM, or the file system. The file-system store is a separate entry, `@marshal/records/fs`.

`apps/mobile` is an Expo app. The web build is first. iOS and Android use the same shell later. The app calls library commands. Price files, rule packs, and letter templates live in packages the app composes.

There is no Marshal server. A model vendor, if the patient connects one later, sees only what the disclosure log records.

## Adding a pack

A price file or a state pack exports an analyzer and cites a primary source, an effective date, and a version. It includes tests. It does not change the archive schema. See `CONTRIBUTING.md`.
