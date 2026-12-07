# Breeze

A one-handed, AI-forward lifting tracker for iOS.
See [docs/spec.md](docs/spec.md) for the full v1 spec.

## Layout

- `App/` - the iOS app target: SwiftData models, SwiftUI features, resources.
- `Packages/BreezeKit/` - pure domain logic (units, exercise catalog, workout rules), testable without a simulator.
- `UITests/` - XCUITest flows.
- `project.yml` - XcodeGen project definition.
  The `.xcodeproj`, `Info.plist` and entitlements are generated and not committed.

## Requirements

- Xcode 26 or later.
- XcodeGen, SwiftLint and swift-format: `brew install xcodegen swiftlint swift-format`.

## Getting started

```bash
xcodegen generate
open Breeze.xcodeproj
```

To run on a device, set your team in `DEVELOPMENT_TEAM` in `project.yml` and create the `iCloud.com.axelvandenheuvel.breeze` CloudKit container in your developer account.

## Checks

```bash
scripts/test-kit.sh
```

```bash
swift-format lint --strict --recursive App UITests Packages/BreezeKit/Sources Packages/BreezeKit/Tests
```

```bash
swiftlint lint --strict
```

`scripts/test-kit.sh` runs BreezeKit's tests and also works with only the Command Line Tools installed.
The full suite, including UI tests, runs in Xcode or CI with `xcodebuild test -scheme Breeze`.
