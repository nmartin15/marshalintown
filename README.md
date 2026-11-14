# Marshal

Marshal helps a patient read a medical bill, compare it with a public benchmark, and prepare the next letter. The record stays in an archive the patient keeps. There is no Marshal account and no server holding bills.

The software is licensed under the GNU Affero General Public License, version 3. See `LICENSE` and `ARCHITECTURE.md`.

## Product shell (iOS)

The shipping phone UI is the SwiftUI app in [`apps/Marshal`](apps/Marshal). Open `apps/Marshal/Marshal.xcodeproj` in Xcode, run on a simulator or device.

- **Sample bill** runs the analyzers and drafts letters / a call card.
- **Camera** saves bill pages into the local archive on this phone.
- **Photo read** uses on-device Apple Vision by default (tokens + boxes stay on the phone). You confirm shaky lines, then the same analyzers run.
- **Later envelopes** (itemized, EOB, statement, denial, other) attach to the same case and re-run checks.

Swift packages under `apps/Marshal/Packages/` port the archive and analyzers used by the sample and photo paths.

### Reading bills (default vs optional cloud)

**Default — nothing extra to configure.** Photograph the bill, tap **That's the whole bill** / **Read on this phone**. Apple Vision runs on the device. No Marshal account, no API key, no network OCR.

**Optional — cloud layout OCR.** Only if you want a vendor layout model (denser tables, etc.) instead of on-device Vision:

1. Create an [Azure Document Intelligence](https://learn.microsoft.com/azure/ai-services/document-intelligence/) resource (or equivalent you wire yourself).
2. On your machine only, set:
   - `MarshalLayoutOcrEndpoint` — resource endpoint URL  
   - `MarshalLayoutOcrKey` — API key  
   in the app Info.plist (local Xcode build setting / xcconfig you do **not** commit) or in the simulator/device UserDefaults under those same keys.
3. Rebuild and run. The saved-pages screen then offers **Send pages for layout read** next to the on-device option.
4. Each page calls `recordDisclosure` **before** the image leaves the phone. Disclosures show on the results screen.

Do not commit keys, `.xcconfig` secrets, or real bills. Without those two values, the cloud button never appears and the app stays fully on-device. Details: [`apps/Marshal/README.md`](apps/Marshal/README.md).

## What works today

The archive format, the commands that change it, and the first analyzers:

- duplicate lines
- totals that do not add up
- a request for an itemized bill when the upload has no codes
- a benchmark comparison, using whatever fee file you load
- Washington charity care screening
- a No Surprises Act screening
- an itemized-bill letter and a charity-care application request
- a letter that names a specific charge, and a call card with the same facts
- next-step cards for good faith estimate, surprise-bill inquiry, and insurer appeal when the facts support them
- bill to explanation-of-benefits line matching
- passphrase export and import of the local archive bundle

The patient path, including how long each step takes without Marshal and with it, is [docs/hospital-bill-flow.md](docs/hospital-bill-flow.md).

The fee file shipped with the demo is sample data. It is not a CMS Medicare fee schedule. The phone screen says so.

## TypeScript reference (Expo demo)

The TypeScript monorepo (`packages/*`, `apps/mobile`) remains the reference implementation and test bed for archive/analyzer behavior. The Expo web shell was an early clickable demo; prefer the iOS app for product work.

```bash
pnpm install
pnpm test
pnpm web
```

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

Documents live in the archive. Tests use invented providers and invented patients. Do not put a real bill in the repository. On iOS, pages stay in Application Support on the device. Optional cloud layout OCR is off unless you configure it yourself; when used, each page is listed in the case disclosure log before it is sent.
