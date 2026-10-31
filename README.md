# Marshal

Marshal helps a patient read a medical bill, compare it with a public benchmark, and prepare the next letter. The record stays in an archive the patient keeps. There is no Marshal account and no server holding bills.

The software is licensed under the GNU Affero General Public License, version 3. See `LICENSE` and `ARCHITECTURE.md`.

## What works today

The archive format, the commands that change it, and the first analyzers:

- duplicate lines
- totals that do not add up
- a request for an itemized bill when the upload has no codes
- a benchmark comparison, using whatever fee file you load
- Washington charity care screening
- a No Surprises Act screening
- an itemized-bill letter and a charity-care application request

The fee file shipped with the demo is sample data. It is not a CMS Medicare fee schedule. The report says so. Photo and PDF reading through a model is not connected yet. You can paste a simple text bill, or open the sample case.

## Develop

Node 20 or newer, and pnpm. The phone shell uses Expo 58, which calls a Node 22 API. `pnpm web` loads a one-line compatibility shim so Node 20 can start it.

```bash
pnpm install
pnpm test
pnpm web
```

The web app opens a sample bill and can also take household facts plus a pasted bill. Download saves the archive. A passphrase encrypts that download.

## Sample bill text

```text
DOCUMENT itemized_bill
PROVIDER Northwater Hospital
SERVICE 2026-03-02
DUE 18000
LINE 1 2026-03-02 99283 "Emergency visit, moderate" 1 45000
```

Amounts are cents. `99283` in the sample fee file is a demo rate, not a Medicare payment.

## Privacy

Documents live in the archive. Tests use invented providers and invented patients. Do not put a real bill in the repository. The demo stores data in the browser tab until you download it or close the tab.
