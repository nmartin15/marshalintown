# Marshal (iOS)

Native SwiftUI shell for Marshal. This is the product phone app.

**Who should use which install path?** See the root README: [Get Marshal on your iPhone](../../README.md#get-marshal-on-your-iphone) (everyone else / TestFlight, technical users / Xcode, developers / contributors).

Open `Marshal.xcodeproj` in Xcode 16+, pick an iPhone simulator or device, and run.

**Try it without a real bill:** tap **See a sample**, or photograph a made-up statement. Full fake-bill recipe and privacy notes are in the root [`README.md`](../../README.md#try-it).

If you change `project.yml`, regenerate with:

```bash
xcodegen generate
```

Local Swift packages:

- `Packages/MarshalRecords` — archive, store, library commands
- `Packages/MarshalAnalyze` — bill parse, analyzers, letters
- `Packages/MarshalFixtures` — sample bill and demo fee/hospital data

Current build:

- Sample bill → check lines (ZIP for local prices) → **Price check** + findings → letters
- Synthetic fee schedule with ZIP markups for common ED/imaging/lab codes (not Medicare / not insurer rates)
- Camera pages saved on-device
- On-device Apple Vision text recognition groups tokens into lines; shaky lines can be confirmed or corrected before analyzers run
- Later envelopes (itemized, EOB, statement, denial, other) attach to the same case and re-run checks
- Facts entry for ZIP, coverage, visit, good faith estimate, and denial details
- Next-step cards for itemized / charity / dispute / GFE / surprise-bill / appeal (says when a letter is not ready)
- Bill↔EOB line matching when an explanation of benefits is on the case
- Export / import the local archive as JSON (optional passphrase)

## How bill reading works

### Default (what most people should use)

No cloud account. No API keys.

1. Take photos of the bill pages.
2. Tap **That's the whole bill** (or **Read on this phone** if a cloud reader is also configured).
3. Apple Vision extracts text and boxes on the device.
4. You confirm or fix shaky lines, then analyzers and letters run.

That is the supported open-source path. Clone, open Xcode, run.

### Optional: Azure layout OCR (leaves the phone)

Use this only when you deliberately want a cloud layout model. It is **off** unless you add credentials on your machine.

| Key | Where | What |
| --- | --- | --- |
| `MarshalLayoutOcrEndpoint` | Info.plist user-defined setting, or `UserDefaults` | Azure Document Intelligence endpoint, e.g. `https://YOUR-RESOURCE.cognitiveservices.azure.com` |
| `MarshalLayoutOcrKey` | same | The resource API key |

**Info.plist (local only):** in Xcode → Marshal target → Info → add the two keys, or inject them from a gitignored xcconfig. Do not push keys to GitHub.

**UserDefaults (simulator/device):** set the same two string keys before launch if you prefer not to touch the plist.

When both values are present:

- The saved-pages screen shows **Read on this phone** and **Send pages for layout read**.
- **Send pages for layout read** uses `DisclosureGatedLayoutReader` → `recordDisclosure` for each page, then Azure `prebuilt-layout`.
- Results list those disclosures under **Left this phone**.

When either value is missing, only the on-device path is offered. See `LayoutOcrConfig.swift` and `AzureDocumentIntelligenceLayoutClient.swift`.

Other vendors (Textract, Document AI) are not wired; new clients must implement `LayoutOcrClient` and go through the disclosure gate. Never send a page without `recordDisclosure` first.

### TestFlight archive

This is how maintainers ship a build for **everyone else** (patients who will not open Xcode). Testers install via Apple’s TestFlight app. Do not commit certificates, API keys, or provisioning profiles.

1. Enroll in the [Apple Developer Program](https://developer.apple.com/programs/) and create an App Store Connect app record for Marshal.
2. Set your Apple team id in `project.yml` (`DEVELOPMENT_TEAM`) or Xcode Signing (local only if you prefer not to commit a personal team id).
3. `xcodegen generate` if you changed `project.yml`.
4. In Xcode: Product → Archive, then Distribute App → App Store Connect → TestFlight, or:

```bash
xcodebuild -project Marshal.xcodeproj -scheme Marshal -destination 'generic/platform=iOS' -archivePath build/Marshal.xcarchive archive
xcodebuild -exportArchive -archivePath build/Marshal.xcarchive -exportPath build/export -exportOptionsPlist ExportOptions-TestFlight.plist
```

5. In App Store Connect → TestFlight, add internal and/or external testers (external builds may need a short Beta App Review).
6. Copy the public TestFlight link into the root README section **Get Marshal on your iPhone → Everyone else** so non-developers have a one-tap install path.

Until that link is published, non-developers cannot install from GitHub alone.
