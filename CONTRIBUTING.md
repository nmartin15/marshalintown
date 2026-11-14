# Contributing

Marshal is an AGPL-3.0 project. A contribution that changes the archive format, a rule, or a price comparison needs tests and a citation. Do not add real patient documents.

## Repository map

- `packages/records` is the archive, the commands, and the portable export. It stays free of React and of pricing rules.
- `packages/analyze` holds the core bill checks, the report text, the letters that exist today, and the text-bill parser.
- `packages/pricing-medicare` loads a fee file and compares lines to it.
- `packages/rules-wa` is the Washington charity care pack.
- `packages/rules-federal` is the No Surprises Act screening.
- `packages/fixtures` builds the demo archive.
- `apps/mobile` is the Expo shell. It calls commands. It does not decide whether a charge is wrong.
- `apps/Marshal` is the shipping iOS product shell (SwiftUI + local Swift packages). Prefer it for product UI work.

## Reading bills

The default path is on-device Apple Vision. Contributors and users do not need Azure or any OCR vendor to build or run the app. You also do not need a real medical bill: use **See a sample** or the fake-bill recipe under **Try it** in the root `README.md`.

Cloud layout OCR is optional. If you enable it, use local-only credentials (`MarshalLayoutOcrEndpoint`, `MarshalLayoutOcrKey`) and never commit them. Every vendor call must go through `recordDisclosure` before image bytes leave the device. See the root `README.md` and `apps/Marshal/README.md`.

## Archive changes

Schema version lives on `manifest.json`. Adding a field a new reader can ignore is fine. Renaming or removing a field needs a migration and a fixture saved under the old shape. A sent letter, an original document, and a patient correction are not rewritten by a migration.

Money stays integer cents. Service dates stay `YYYY-MM-DD`.

## Add a state pack or a price file

1. Copy the shape of `packages/rules-wa` or `packages/pricing-medicare`.
2. Export an analyzer with a stable `id` and `version`.
3. Cite the primary source: statute, agency page, or data file, with the version and the date it took effect.
4. Return `blocked` with the missing facts instead of guessing.
5. Add fixtures for a clear match, a clear non-match, and a missing fact.
6. Keep report text at a sixth to eighth grade reading level. Do not use the words "overcharged," "you were overcharged," or "illegal."
7. Do not add AMA CPT descriptors or NUBC revenue-code text.

A hospital tier list or a fee schedule that is not the official file must say so in its citation. The report repeats that citation.

## Letters

A new letter is an action strategy with a list of required facts. If a fact is missing, return it and do not draft around it. Letters may use numbers that already exist on the case. They do not invent prices, codes, or legal conclusions.

## Privacy

Do not log document text. The activity log stores command names and ids. A model call from a future client must call `recordDisclosure` before the request is sent. Do not add analytics that read bill contents.

## Checks

```bash
pnpm test
pnpm typecheck
```
