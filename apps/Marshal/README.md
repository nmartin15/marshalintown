# Marshal (iOS)

Native SwiftUI shell for Marshal. This is the product phone app.

Open `Marshal.xcodeproj` in Xcode 16+, pick an iPhone simulator or device, and run.

If you change `project.yml`, regenerate with:

```bash
xcodegen generate
```

Local Swift packages:

- `Packages/MarshalRecords` — archive, store, library commands
- `Packages/MarshalAnalyze` — bill parse, analyzers, letters
- `Packages/MarshalFixtures` — sample bill and demo fee/hospital data

Current build:

- Sample bill → findings → letters
- Camera pages saved on-device
- On-device Apple Vision text recognition groups tokens into lines, then runs analyzers (no network OCR vendor)

Vendor layout-OCR (Azure/Textract/Document AI) is still future work.
