# Marshal architecture

Marshal helps a patient understand a medical bill, see how it compares with public prices, and prepare the next letter. The patient keeps the record. Marshal does not hold it. The path from a summary bill to a line-specific letter, with the hours and the waits, is [docs/hospital-bill-flow.md](docs/hospital-bill-flow.md).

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
cases/{caseId}/pages/{pageId}.json
cases/{caseId}/page-blobs/{pageId}
cases/{caseId}/extractions/{extractionId}.json
cases/{caseId}/ocr/{extractionId}.json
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
- `addPage` appends another page of the same document. The first photo stays page 1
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

## Reading a hospital bill

A hospital statement is not one page. A typical stay arrives as a summary page, then many itemized pages. Facility charges and physician charges are often separate documents. Itemized rows use revenue codes, a description, units, and a money column. A CPT code is often missing. The money is small, dense, and easy to misread as a neighbor column.

One photo is one page. `addDocument` stores the first page. `addPage` stores the next pages on that same document, in order. A document that has no page records yet is treated as a single page, so older archives still open.

The number reader is a layout OCR service, not a chat model and not a plain text OCR pass. Azure Document Intelligence layout, Amazon Textract tables, and Google Document AI all return words with boxes and a confidence. On-device Apple Vision is the default. An optional Azure Document Intelligence `prebuilt-layout` client is wired behind `DisclosureGatedLayoutReader`: each page calls `recordDisclosure` before the image bytes leave the phone. Credentials stay out of the repository (`MarshalLayoutOcrEndpoint` / `MarshalLayoutOcrKey`).

The path from a photo to a line:

1. Save the page bytes. Nothing is sent.
2. The patient adds the next page, or marks the bill complete.
3. A layout reader returns tokens: the printed text, a box on that page, and a confidence. Those tokens are stored beside the extraction so a later parse does not call the vendor again.
4. Marshal's own code groups tokens into rows and columns. It does not ask a model to invent the digits.
5. A model may label a column or a page role (summary, itemized, explanation of benefits). A label is kept only when every number it emits is already one of the tokens.
6. Each money field keeps the raw glyphs (`1,250.00`), a confidence, and a normalized box. The integer cents are the resolved value. A correction by the patient still wins.
7. Header fields, such as the hospital name, the account, and the total, stay as candidates. They are not written onto the episode until the patient confirms them. A bad read must not become the address on a letter.
8. Analyzers run on the confirmed lines. A low-confidence amount or code is not compared with a fee schedule, and it is not counted as an error dollar. The patient is asked to check that number on the page.

A single vision-model call that returns JSON is not this path. It can drop a digit, swap columns, or smooth a total so the lines appear to add up.

## What happens after the pages are read

1. Classify each page.
2. Extract lines with the raw text and the box. The patient can correct them.
3. Match a bill line to an explanation-of-benefits line. High-confidence pairs (same code and date) are written as `lineMatch:{billLineId}` assertions. The patient can confirm or change pairs on the match screen.
4. Run analyzers. Each one returns findings, benchmarks, protections, deadlines, or the facts it still needs.
5. Offer a next step only when the facts support it. A summary bill can request an itemized bill. It cannot draft an insurer appeal.
6. Draft a letter from one run. Keep the patient's edits.
7. Record a deadline and file the response back into the case.

Action kinds reserved now:

| Kind | First build |
| --- | --- |
| `request_itemized_bill` | Letter |
| `request_charity_care` | Letter asking for the hospital's application |
| `dispute_provider_bill` | Letter that names the line, plus a call card with the same facts |
| `appeal_insurer_denial` | Letter when a denial is on the case and the reason plus deadline are entered |
| `nsa_complaint` | Inquiry letter when surprise-bill protection is yes or maybe |
| `gfe_dispute` | Letter when the $400 good faith estimate gap facts are on the case |

An action kind that has no letter yet still appears as a next step. The app says the letter is not ready and lists the missing facts. It does not invent one.

## Analyzers

An analyzer is a pure function of a case view plus a clock. It does not read the network and it does not call a model.

Built now:

- missing itemized bill, and lines with no printed code
- low-confidence extraction lines, including a single field whose read was uncertain
- duplicate codes on the same day, unless a modifier such as 26 and TC separates them
- totals that do not match the lines
- Medicare Physician Fee Schedule comparison, when a fee file is loaded
- Washington charity care screening
- No Surprises Act screening
- bill to explanation-of-benefits line matching, including unmatched lines and amount gaps on matched pairs

A finding has a severity (`info`, `review`, `likely_error`), a confidence, evidence, citations, and the action kinds it supports. `possibleErrorCents` is set only for a concrete billing error such as a duplicate line. A gap versus Medicare is not an error dollar. Charity care is not an error dollar.

The wide-gap review fires only when the billed amount is at least three times a locality-adjusted market estimate (Medicare-shaped rate × locality markup), the care setting was provided, and both the code and the billed amount were read with more than low confidence. A national rate is shown and does not raise that flag. Three is a named constant (`WIDE_GAP_RATIO`). Benchmarks keep both the Medicare-shaped amount and the markup-adjusted typical local estimate. A sample fee file must be labeled as a sample. The report uses the word Medicare for a rate only when the file's publisher is the Centers for Medicare & Medicaid Services.

Washington charity care follows RCW 70.170.060 for dates of service on or after July 1, 2022. The discount applies to the patient-responsibility portion of a hospital bill. The 2026 HHS poverty guidelines are the loaded income table. Another year, an unknown hospital tier, or a non-hospital bill does not receive a guessed result. Partial discounts mention that a hospital may consider assets. The hospital still decides.

The federal screening can return yes for the good faith estimate dollar test when the entered facts meet 45 CFR 149.620, including the $400 gap and the 120-day window. Balance-billing protection stays yes only when the answers support it, and otherwise stays maybe or no. Ground ambulance is reported as outside that protection.

Text extraction of a simple fixture bill is built. The page, box, and token fields are in the archive. A live Azure layout-OCR client is available when configured. A call to one has to go through `recordDisclosure` first, one page at a time.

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
