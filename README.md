# Breeze

A one-handed, AI-forward lifting tracker for iOS.
See [docs/spec.md](docs/spec.md) for the full v1 spec.

## Layout

- `App/` - the iOS app target: SwiftData models, SwiftUI features, resources.
- `Packages/BreezeKit/` - pure domain logic (units, exercise catalog, workout rules), testable without a simulator.
- `AppTests/` - app unit tests (Swift Testing) for persistence and screen logic, run against an in-memory store.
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

Signing uses the team in `DEVELOPMENT_TEAM` in `project.yml`, with automatic signing and the `iCloud.com.axelvandenheuvel.breeze` CloudKit container.

Unsigned builds have no iCloud entitlement, and CloudKit terminates a process without it.
Build them with `BREEZE_ICLOUD_SYNC=NO` so the app keeps its data on-device instead:

```bash
xcodebuild build -scheme Breeze -destination "platform=iOS Simulator,name=iPhone 17" CODE_SIGNING_ALLOWED=NO BREEZE_ICLOUD_SYNC=NO
```

## Checks

```bash
scripts/test-kit.sh
```

```bash
swift-format lint --strict --recursive App AppTests UITests Packages/BreezeKit/Sources Packages/BreezeKit/Tests
```

```bash
swiftlint lint --strict
```

`scripts/test-kit.sh` runs BreezeKit's tests and also works with only the Command Line Tools installed.
The full suite, including UI tests, runs in Xcode or CI with `xcodebuild test -scheme Breeze`.

## Trying it with sample data

Debug builds launched with `-ui-testing -sample-data` start from an in-memory store holding a few templates and a week of workouts, so the calendar has rings to show.
In Xcode, add both arguments under Product > Scheme > Edit Scheme > Run > Arguments.
Nothing is saved, and your real data is never touched.
