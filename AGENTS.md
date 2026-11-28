# Repository instructions

## Project and scope

NMEA Dashboard is an existing Flutter/Dart marine instrument application. Extend it incrementally for the Samsung Galaxy Tab A7 Lite (SM-T220), with a landscape-first Android interface and locally persisted configuration.

Read `../NMEA_Dashboard_Project_Plan.md` for requirements and milestones and `../NMEA_Dashboard_Development_Setup.md` for environment setup. These documents are outside the Git repository and may not exist in another checkout; ask for them when needed rather than inventing their contents.

The user's general development preference is C#/.NET 9, with some .NET Framework 4.8 and WinForms projects. This repository is explicitly Flutter/Dart: retain its existing platform and architecture unless the user requests a migration.

## Working rules

- Read the relevant implementation before editing. Prefer small changes over rewrites.
- Always use braces `{}` for `if` bodies, including single-statement bodies. Use braced blocks for new or edited control-flow code generally.
- Follow existing Dart conventions and the 100-character formatter width in `analysis_options.yaml`. Avoid formatting unrelated files.
- Preserve working Yacht Devices communications, existing decoding, configured pages, alarms, and settings.
- Do not add a Signal K server, bridge, or NMEA 0183 dependency. RAW NMEA 2000 is the preferred input; retain existing optional protocol support.
- Retain Provider/ChangeNotifier state management unless a concrete requirement justifies a change.
- Preserve `pubspec.lock`. Do not upgrade packages or migrate Android build tooling as incidental cleanup.
- Inspect Git status before editing. Preserve existing user changes, including generated files; do not reset them.
- Keep changes within the requested scope. Report verification actually performed and any remaining limitations.
- User instructions take precedence over this guide. `CLAUDE.md` contains older architecture descriptions; verify its paths and claims against source.

## Follow existing code and maintenance practices

Use the current implementation and its neighboring tests as the primary examples for new work. Minimize deviation from how this repository is written, organized, tested, and maintained, subject to explicit user requirements such as braced `if` bodies.

- Before implementing a change, inspect a comparable existing feature and its tests. Follow their naming, file placement, class structure, imports, documentation, error handling, and logging conventions.
- Extend existing properties, formatters, settings/specifications, cell creation, and Provider patterns where appropriate. Reuse existing helpers instead of creating parallel infrastructure.
- Preserve public behavior, configuration compatibility, and generated-code workflows. Keep business logic in the existing state/parsing layers and presentation in the UI layer.
- Avoid unrelated refactoring, stylistic modernization, new architectural layers, new dependencies, and replacement state-management or test frameworks.
- When an existing pattern cannot satisfy the requirement, use the smallest necessary departure and explain the reason and compatibility implications in the change report. This is not an additional approval requirement.
- Treat audit findings as items to investigate when relevant, not authorization for a broad cleanup or redesign.

### Test conventions

- Follow the corresponding existing tests' organization, naming, assertions, fixtures, and setup/teardown practices. Extend the appropriate test file when practical.
- Reuse existing test utilities, fake clocks/timers, network fixtures, and widget harnesses where applicable. Add a helper only when existing support is insufficient.
- For behavior changes and bug fixes, add focused cases that verify externally observable behavior and meaningful edge cases. For regressions, demonstrate the failing behavior before the fix when practical.
- Do not weaken or remove existing assertions merely to make a change pass. Do not introduce another testing framework or broadly rewrite fixtures.
- Keep tests deterministic and independent of live boat hardware or internet access. Perform simulator/device checks separately where needed.
- Use the existing analyzer configuration and test commands. Report pre-existing findings separately from new regressions.

## Current architecture

Data flow:

`TCP/UDP -> splitter -> validator -> PGN/sentence parser -> BoundValue -> DataSet/DataElement -> Provider widgets`

| Area | Current location and role |
|---|---|
| Application composition | `lib/main.dart`: providers, theme, and horizontal `PageView` |
| Transport | `lib/state/network.dart`: TCP client, UDP listener, retry/reconnect, lifecycle/network monitoring |
| RAW framing | `lib/state/parsing/2000/raw.dart`: Yacht Devices ASCII CAN frames and fast-packet assembly |
| NMEA 2000 decoding | `lib/state/parsing/2000/common.dart` and PGN-numbered part files |
| NMEA 0183 decoding | `lib/state/parsing/0183/` |
| Parsing infrastructure | `lib/state/parsing/common.dart`, `splitters.dart`, `validators.dart` |
| Value model | `lib/state/values.dart`: `BoundValue`, typed values; `lib/state/common.dart`: properties, dimensions, sources |
| State aggregation | `lib/state/data_set.dart`: network/local/computed/derived elements |
| Per-value state | `lib/state/data_element.dart`: values, stale-data expiry, notifications, history/statistics/alarm integration |
| Derived calculations | `lib/state/derived_data.dart`: arithmetic transformations and computed VMG |
| Settings | `lib/state/settings/common.dart`: settings composition; sibling files handle network, pages, UI, formats, alarms, derived data |
| Serializable configuration | `lib/state/settings/specs.dart`: `DataPageSpec`, `DataCellSpec`, and related specifications |
| Formatting | `lib/state/formatting.dart`: unit conversion and missing-value formatting |
| Dashboard page | `lib/ui/pages/data_table.dart`: grid, menu, alarm notifications, page settings access |
| Cells | `lib/ui/cells/`: current values, statistics, history, text/error states, cell factory |
| Forms and theme | `lib/ui/forms/`, `lib/ui/theme.dart` |
| Tests | `test/state/`, `test/ui/` |
| Recorded stream replay | `scripts/test_server.py`, including RAW support; inspect `--help` before use |

Existing page specifications contain a `layout` field defaulting to `grid`; the page renderer also supports optional `wind`, `multiWind` and `windReadouts` layouts. `lib/ui/pages/wind.dart` binds network elements to the presentation-only instrument in `lib/ui/instruments/wind.dart`. `lib/ui/pages/multi_wind.dart` adds the stacked speed/depth panel using `lib/ui/instruments/speed_depth.dart` and `numeric.dart`. Both retain the existing page shell and alarm handling. Optional `MultiWindSpec` settings keep instrument order, units and depth reference separate from grid cells; old pages omit this configuration. Numeric cells bind to a single element. The windReadouts layout uses eight separate windCells (left column then right) and the existing cell factory/editor; retain these independently of grid cells when editing pages. Bundled PageTemplate factories create fresh editable page/cell keys, added through the page editor without replacing existing pages. Keep networking outside painters.

## Instrument requirements and agreed clarifications

- Reuse horizontal swiping and add new page layouts without replacing existing configured grids.
- The stacked speed/depth panel has a much larger top value and a smaller bottom value. Allow speed/depth or depth/speed order.
- The NX2 reference concerns value placement and relative sizing only. Do not reproduce buttons, bezels, or branded instrument hardware. Call it a stacked speed/depth panel.
- Circular wind instruments are Raymarine-inspired, using original vector artwork with Flutter `CustomPainter`. Scale to available space and avoid scrolling in the dual layout.
- Selected visual references are `../Screens/Wind_Dial_Apparent_And_True_Pointers_Detail.png` and `../Screens/Navigation_Compass_With_Side_Readouts.png`. These images are outside the Git repository. Prioritize the reusable wind dial; surrounding readings/positions can be chosen later, likely boat speed, heading and depth. Support multiple wind-screen variations through shared widgets and existing configuration patterns.
- Useful autopilot/active-route navigation information may be displayed when available and validated on the network. Do not infer availability from a reference image or add autopilot command transmission as part of display work.
- Distinguish apparent and true wind through shape/labels as well as colour. Keep bow-relative signed angles distinct from geographic bearings and magnetic references.
- Keep circular dial gestures from interfering with horizontal page swipes; a noninteractive dial is a suitable initial implementation.
- Missing, invalid, or stale instrument fields must show an unavailable state, with `--` for the new displays. Never synthesize authoritative navigation or performance data.
- Make depth reference and calibration explicit; apply offsets only once.
- Defer polar performance, laylines, target speeds, and other advanced sailing calculations until their models and inputs are validated.
- Preserve offline operation and the ability to leave the app for Navionics. Kiosk restrictions are optional.

## Data concerns to verify before extending

The initial source audit identified these limitations; recheck the current code before treating them as unresolved:

- PGN 130306 maps supported non-apparent wind speeds into one true-wind property, while only some reference types provide angles. Reserved/unavailable references are now ignored. Preserve reference semantics and coherent speed/angle pairing; individual source/reference selection remains unresolved.
- CAN source addresses reach framing/validation but do not survive into the current property-based network value model. `Source.network` is not an individual sensor identity. Preferred-source/instance selection needs deliberate design.
- Existing stale-data timers are useful, but there is no complete measurement timestamp/provenance model. Notification timing is not measurement age.
- Notifications are throttled; verify the latest value is eventually published when traffic stops inside the throttle window.
- PGN 129284 currently exposes only range and true bearing. PGN 129285/waypoint names and network ETA need additional support if required.
- Validate heading/deviation/variation, depth offsets, route validity, and true-wind conventions against recorded traffic and B&G readings.
- Do not assume simulator success proves real-boat PGN availability or gateway settings.

## Commands and generated files

Run from the directory containing `pubspec.yaml`:

```powershell
flutter pub get
flutter analyze
flutter test
dart run build_runner build
flutter build apk --debug
flutter run
```

Analysis, code generation, and unit/widget tests do not require the Android SDK. APK builds and Android device runs require a compatible Android SDK/JDK setup. Flutter is currently installed by the user at `F:\MobileDev\flutter`; do not hard-code that machine-specific path into project files.

`dart run build_runner build` regenerates:

- `lib/state/settings/specs.g.dart` from JSON-serializable specifications.
- `lib/state/parsing/property_sets.g.dart` through `tool/property_support_builder`, based on property references in parser sources.

After changing parser property usage or serializable specifications, regenerate and inspect the resulting diff. Do not hand-edit generated output. The property-support test checks that the generated property sets are current.

## Verification

- Run focused tests appropriate to a change and the full suite for changes spanning parsing, state, or settings. Run static analysis and distinguish errors/warnings from existing informational deprecations.
- The user reported the full test suite passing on 2026-11-27 after code generation. This is a user-reported baseline, not evidence that future edits pass.
- Use recorded/simulator traffic for transport and decoder regressions. Cover malformed/fragmented frames, reconnect, missing fields, and stale input where relevant.
- For instruments, test angle geometry, wraparound, units, partial/missing data, and depth semantics. Verify responsive layout and swiping on the tablet when available.
- Real-boat validation remains necessary, including active-route data from the Zeus 3.
- Do not claim successful APK builds, deployment, or hardware validation unless performed.

## Android deployment

The existing application ID is `com.jsankey.nmea_dashboard`. Release builds use an explicit keystore configuration through `android/key.properties`. Keep signing keys and credentials out of Git, preserve them for updates, and do not silently change the application ID or signing identity.

A differently signed installed application cannot be replaced directly. Preserve/export user configuration before any user-authorized uninstall. Toolchains and caches may live on a separate drive from this repository.
