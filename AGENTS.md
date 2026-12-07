# AGENTS.md: ePager app

Read this first in every session. Architecture and decisions: `docs/PLAN.md`. Status and acceptance
criteria: `docs/MILESTONES.md`. Per-milestone notes: `docs/milestone-notes/M<n>.md`; read only the
ones the task needs.

## What this is
Flutter companion app (iOS + Android) for ePager boards: **Paper** (200x200 e-paper) and
**LCD** (colour LCD).
- Both platforms: scan/pair/connect, capabilities-driven settings, config, per-app allow/block
  (from the board's seen apps), time sync, battery/status, asset upload, firmware OTA, throughput benchmark.
- **Android only:** forwards phone notifications to the board (NotificationListenerService → `NOTIF_POST`).
- **iOS:** the board gets notifications from iOS directly via **ANCS**. The iOS app never sends
  notifications and must never claim it can.
- **iOS is deferred** until the user has a Mac (milestone M8). Until then: Android only, no `ios/`
  folder, but Dart code stays platform-neutral (platform checks behind one `PlatformFeatures` class).

The firmware is a separate repo at `$EPAGER_FIRMWARE_DIR` (default `../epager-firmware`). Its
`contracts/` directory is the **source of truth** for the protocol. **Never edit anything there.**

## Repo layout
```
lib/
  protocol/   pure Dart, import `protocol/protocol.dart`: segments, codec (header + TLV, §2.4 order;
              encode re-validates), logical form, config values, CRC-32, asset container/mono1/app_icon
              ids, typed views (Capabilities, compatibility, DeviceStatus); generated/ registry tables
  ble/        BoardLink interface; BLE link + scanner (universal_ble) and TCP link (fake board, §10)
  session/    BoardSession (Capabilities first, compat gate, req_id matching, events) + typed requests
  features/   devices (BoardController), settings (schema builder), apps (incl. app-icon render + upload),
              assets (transfer engine), status, forwarding (Android), clock_faces (picker screen;
              built-in face names, options and previews, generated); later onboarding, ota, benchmark
  ui/         shared widgets, labels for registry values
  l10n/       app_en.arb (template), app_vi.arb; generated app_localizations*.dart (gen-l10n)
  platform_features.dart   the one place for platform checks
  app_providers.dart       Riverpod providers (dependency injection; overridden in tests)
android/      Kotlin: NotificationListenerService, foreground service, CDM, permission/battery-opt helpers
ios/          (M8, not created yet) Runner only, no Swift plugin unless needed
test/         unit (incl. contract vectors), widget; test/integration/ runs against the fake board over TCP;
              test/support/ (fake board process, in-memory board for widget tests)
tools/        check_contracts, bump_contract, fake_board_run, codegen/ (registry.json + gatt.json → Dart)
docs/         PLAN.md, MILESTONES.md, milestone-notes/M<n>.md, setup.md, contract-requests.md,
              store-listing.md (store forms ↔ site pages)
site/         public website (GitHub Pages): landing page, privacy policy, data & permissions, support.
              Static HTML/CSS, light by default with a light/dark toggle (`theme.js`, localStorage); no third-party requests; must match what the app does
contracts.lock   pinned firmware commit + CONTRACT_VERSION
```

## Commands (status in brackets; update when verified)
- Flutter [VERIFIED 2026-10-12]: stable 3.47.7 / Dart 3.13.5 at `~/development/flutter` (on PATH via
  `~/.bashrc`); Android SDK `~/Android/Sdk` with cmdline-tools; `flutter doctor` Android toolchain OK.
  Two `adb` binaries exist (`/usr/bin` and the SDK's); use the SDK one. Non-interactive shells
  (agents) do not read `~/.bashrc`: prefix commands with `export PATH="$HOME/development/flutter/bin:$PATH";`.
- Contract pin check [VERIFIED M11]: `tools/check_contracts` (exit 1 = mismatch, 2 = bad lock)
- Bump the pin after review [VERIFIED M11]: `tools/bump_contract [--yes] [firmware-ref]` (default ref HEAD)
- All tests [VERIFIED M11]: `flutter test` (unit, widget, the tools' tests (need git + sh), every
  `app+board` contract vector, and the fake-board integration tests; fails, never skips, without the
  firmware checkout and its tools venv)
- Contract vectors only [VERIFIED M2]: `flutter test test/contract`
- Analyze/format [VERIFIED M11]: `flutter analyze` and `dart format --output=none --set-exit-if-changed .`
- Android debug build [VERIFIED M11]: `flutter build apk --debug` (first run ~7 min: Gradle deps, NDK 28.2)
- Play release bundle [VERIFIED 2026-12-06, signed with a throwaway key]: `flutter build appbundle --release`;
  signed with the upload key from `android/key.properties` (gitignored; debug key without it),
  docs/setup.md "Release signing"
- Website [UNVERIFIED: not deployed yet]: `.github/workflows/pages.yml` publishes `site/` on push to
  `main` (Settings → Pages → Source: GitHub Actions). Preview: `python3 -m http.server 8765 --directory site`
- CI: `.github/workflows/ci.yml` [UNVERIFIED: no GitHub remote yet; needs secret `FIRMWARE_DEPLOY_KEY`, docs/setup.md]
- Regenerate protocol tables [VERIFIED M11]: `dart run tools/codegen/gen_registry.dart` (`--check` = drift
  check, also run by `flutter test`); output `lib/protocol/generated/registry.g.dart`, never hand-edit
- Regenerate built-in clock-face names and options [VERIFIED M11; options 2026-12-07]: `dart run tools/codegen/gen_builtin_faces.dart`
  (`--check` also run by `flutter test`); reads the pinned firmware's `components/ui_common/faces/`,
  output `lib/features/clock_faces/builtin_faces.g.dart`. Rerun after every contract bump
- Regenerate clock-face previews [VERIFIED 2026-12-07]: `"$EPAGER_FIRMWARE_DIR/tools/.venv/bin/python"
  tools/codegen/gen_face_previews.py` (`--check` also run by `flutter test`); renders Classic and every
  built-in face per board at 10:10, with every combination of the options that board uses (up to 64
  per face, else defaults only), with the pinned firmware's simulator into `assets/clock_faces/<board>/` and
  `lib/features/clock_faces/face_previews.g.dart`. Rerun after every contract bump
- Integration vs fake board [VERIFIED M11]: `flutter test test/integration` (each test starts its own
  `fake_board --no-screen` on a free port; needs `$EPAGER_FIRMWARE_DIR/tools/.venv` and cmake + ninja
  for the first core build, docs/setup.md). Also part of `flutter test` (tag `integration`;
  `-x integration` skips them)
- Fake board for manual testing [VERIFIED M3]: `tools/fake_board_run [--view] [fake_board args]`
  (127.0.0.1:47800; emulator address 10.0.2.2:47800, the app's debug "Fake board (TCP)" entry)
- Localisations: `flutter gen-l10n` (also runs on `flutter pub get`; `generate: true`); edit the ARB files only
- iOS build: deferred (M8), needs macOS + Xcode

## Conventions
- Dart: `flutter_lints` (plus stricter rules in `analysis_options.yaml`), `dart format` (page width 100), null safety.
  Files `snake_case.dart`; one feature per folder under `lib/features/`.
- Protocol numbers, UUIDs and config keys come **only** from the generated registry. No literals.
- Every decoder bounds-checks and returns a contract status code; unknown tags/messages/config keys
  are skipped, unknown enum values map to the registry fallback, unknown status codes = generic failure.
- UI decides what to show from `Capabilities` (features bits, variant, display, asset_support) and
  from which config keys the board actually returns. Never from the variant name alone.
- Kotlin: small, single-purpose classes; talks to Dart over one MethodChannel/EventChannel pair.
- Simple, readable code; a short comment only where a choice is not obvious.

## Do NOT assume (verify, or leave a `TODO(verify): ...` / `TODO(hw-verify): ...`)
- Message formats, UUIDs, config keys, limits: `$EPAGER_FIRMWARE_DIR/contracts` only.
- Exact iOS pairing + "share system notifications" (ANCS) steps, and whether the iOS app can use the
  same link as the system ANCS client: hardware tests (`docs/PLAN.md` §9).
- BLE throughput, MTU, connection interval: measure (benchmark screen). Never hard-code estimates;
  transfer-time estimates use the measured rate of that phone + board.
- Library APIs: check the installed version's docs/source. Never invent APIs.
- Android background limits (FGS start, CDM presence, OEM battery killers): verify per API level.
- App ID: `one.tdpi.epager` (Android `applicationId`, `namespace` and Kotlin package; decided
  2026-12-06, was `com.tdpi.epager.epager_app`). Permanent once uploaded to Play. Platform channels
  use the `one.tdpi.epager/` prefix.

## Contract handling
- `contracts.lock` pins the firmware commit and CONTRACT_VERSION. `tools/check_contracts` fails if
  the firmware checkout is not at the pinned commit or has local changes under `contracts/`.
  CI checks the firmware repo out at the pin into the sibling path.
- Contract changes: the user reviews the firmware change, then `tools/bump_contract` updates the lock
  and prints the CHANGELOG diff; regenerate, fix code, make all vectors pass, commit together.
- Need a contract change? Write it in `docs/contract-requests.md` and tell the user. Never patch around it.
- All `app+board` vectors must pass (`messages`, `segments`, `config_values`, `crc32`, `transfer`, `app_icons`).
- Runtime: read Capabilities first. Contract major differs → read-only + firmware update only, with a
  clear "update firmware" / "update app" message.

## Privacy and security
- Never log notification content (title, body, app name, app ID, icon ids) by default; use the
  redacting logger. Content logging only behind a debug-build developer toggle.
- Never send notification data to any server. All processing is on the phone and the board.
  The only network use is fetching firmware releases from GitHub, on demand, with no user data.
- OTA: never flash an image that fails the app's signed-image check unless developer mode is on
  (explicit, per-session, debug-visible). The board verifies the signature; the app is a first gate.
- No secrets in the repo.

## Definition of done (per change / milestone)
- `flutter analyze` clean, `dart format` clean, `flutter test` green (incl. all contract vectors),
  `tools/check_contracts` passes; integration tests green against the pinned fake board.
- New behaviour has tests. Hardware-only items are `TODO(hw-verify)` and listed in `docs/PLAN.md` §9.
- `AGENTS.md` commands marked verified when they are; `docs/MILESTONES.md` status and
  `docs/milestone-notes/M<n>.md` updated.

## Working agreement
- One milestone at a time, only after the user approves the plan. Small, focused commits.
- After each milestone: write `docs/milestone-notes/M<n>.md` (done, verified and how, not verified,
  decisions), link it from `docs/MILESTONES.md`, report to the user, then **stop for review**.
- Open questions go to `docs/PLAN.md` §8; ask rather than guess on anything in the do-not-assume list.
