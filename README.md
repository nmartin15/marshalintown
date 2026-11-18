# Marshal

Marshal helps a patient read a medical bill, compare it with a public benchmark, and prepare the next letter. The record stays in an archive the patient keeps. There is no Marshal account and no server holding bills.

The software is licensed under the GNU Affero General Public License, version 3. See `LICENSE` and `ARCHITECTURE.md`.

## Try it

You do **not** need a real medical bill. Use the built-in sample, or photograph a fake bill you invent in two minutes.

### 1. Run the iOS app

Open [`apps/Marshal/Marshal.xcodeproj`](apps/Marshal) in Xcode 16+, pick an iPhone simulator or device, press Run.

### 2. Fastest path — sample bill

First launch may ask for state / household / coverage; tap **Skip for now** if you want. On the home screen, tap **See a sample** → confirm ZIP `98101` on the line-check screen → **Continue** → **See the letters**.

On results, look for **Price check** (loaded benchmark + typical local estimate with a synthetic ZIP markup) and a wide-gap note on the CT line (`70450`). That exercises findings, next steps, and drafts without the camera. **Back** opens a thin case home (documents + jump to findings).

### 3. Bundled fake photos (Vision path, no inventing)

Repo copies live under [`docs/sample-bills/`](docs/sample-bills) and ship in the app as [`apps/Marshal/Marshal/SampleBills/`](apps/Marshal/Marshal/SampleBills).

- **Use sample photos** → read → confirm **Itemized bill** if asked → check lines → continue. Optional: **Add a later envelope** → **Use sample EOB photo** → **Match EOB lines**.
- **Use sample summary** → read → confirm **Summary statement** → expect *“This is a summary bill.”* and an **Ask for an itemized bill** letter.

### 4. Fake bill recipe (camera / invent your own)

Make a pretend hospital statement. Notes, Pages, Google Docs, or a text file is enough. Use invented names only.

Paste something like this, make the text large, then screenshot it (or print it and photograph it with the simulator photo library / device camera):

```text
Northwater Hospital
Account A-100
Service date 2026-03-02
ZIP 98101

Date       Code   Description                 Charge
2026-03-02 99283  Emergency visit, moderate   450.00
2026-03-02 71046  Chest x-ray, two views       80.00
2026-03-02 71046  Chest x-ray, two views       80.00
2026-03-02 70450  CT scan, head              2400.00

Total charges                               3010.00
Amount due                                   180.00
```

In the app:

1. **Take photo** (or add from the photo library on the simulator).
2. **Use this photo** → add a second page if you want a stack → **That's the whole bill** / **Read on this phone**.
3. Confirm or fix any shaky lines, enter the bill’s **ZIP** (needed for local prices) → **Continue**.
4. On results, check **Price check** for matched codes. Open **See the letters**, try **Add facts** (ZIP lives there too), and optionally **Export archive**.

**Optional fake EOB** (same case): invent a second page titled “Explanation of Benefits” / “This is not a bill” with the same codes and different amounts. From results, **Add a later envelope** → Explanation of benefits → photograph it → then **Match EOB lines**.

Tips that help Vision: high contrast, one page per photo, codes and money in clear columns, dollars with cents (`450.00`).

### 5. If you ever use a real bill

Only on your own phone. Do not commit photos, exports, or account numbers. Do not paste real bills into GitHub issues or PRs. Leave optional cloud layout OCR off unless you accept that those pages leave the device (each send is logged as a disclosure).

## Product shell (iOS)

The shipping phone UI is the SwiftUI app in [`apps/Marshal`](apps/Marshal).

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
