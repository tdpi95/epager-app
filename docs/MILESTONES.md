# Milestones

Status values: `planned` · `in progress` · `done` · `blocked`. One milestone at a time; each ends with a notes file `docs/milestone-notes/M<n>.md` (linked in the table) and a stop for review. "Fake board" = the firmware repo's `tools/fake_board` over TCP at the pinned commit.

| # | Milestone | Status | Notes |
| --- | --- | --- | --- |
| M0 | Plan (AGENTS.md, PLAN.md, MILESTONES.md) | done (approved 2026-10-12) | [M0.md](milestone-notes/M0.md) |
| M1 | Repo setup, contracts.lock, check_contracts, CI | done (CI not run yet: no remote) | [M1.md](milestone-notes/M1.md) |
| M2 | Dart protocol layer + all contract vectors | done | [M2.md](milestone-notes/M2.md) |
| M3 | Fake-board integration, settings UI, config, seen apps | done, awaiting review (BLE not run on hardware) | [M3.md](milestone-notes/M3.md), including the frosted header and tab bar follow-up |
| M4 | Transfer engine and app-icon upload | done (2026-11-30: scope cut to app icons, accepted by the user; image upload moved to M9) | [M4.md](milestone-notes/M4.md) |
| M5 | Android forwarding, onboarding, foreground service, reconnect | done, awaiting review (core BLE path exercised on Android 16) | [M5.md](milestone-notes/M5.md), including the Android launcher icon and forwarding header follow-ups |
| M6 | OTA over BLE | done (2026-12-06; full update verified on LCD, rest of H6 open) | [M6.md](milestone-notes/M6.md) |
| M7 | Throughput benchmark + hardware verification notes | planned |  |
| M8 | iOS | blocked: needs a Mac |  |
| M9 | Image assets (backgrounds, upload UI, asset list) | planned (deferred from M4 on 2026-11-30) |  |
| M10 | Demo board (no hardware; Play review) | done, awaiting review (2026-11-30) | [M10.md](milestone-notes/M10.md), including the scrolling demo banner |
| M11 | Contract 0.19.0, saved Wi-Fi networks and paired phones | done, awaiting review (2026-12-06) | [M11.md](milestone-notes/M11.md) |

M1-M7 are **Android only** (iOS deferred, PLAN §1). Their Dart code stays platform-neutral.

---

## M1: Repo setup, contract pin, CI

- **Goal:** a buildable Flutter skeleton that refuses to build against the wrong contract.
- **Depends on:** plan approval; app ID prefix (PLAN §8 Q5). CI only runs once the repo has a GitHub remote and firmware checkout credentials (Q3), and the pinned firmware commit is pushed.
- **Deliverables:** `git init`; Flutter project (`epager_app`, Android only, minSdk 26, ID prefix from Q5); `analysis_options.yaml`; `contracts.lock` (firmware commit, CONTRACT_VERSION, firmware remote); `tools/check_contracts` (honours `EPAGER_FIRMWARE_DIR`, default `../epager-firmware`); `tools/bump_contract <ref>` (shows `contracts/CHANGELOG.md` diff old→new pin and the new version, asks for confirmation, rewrites the lock); CI workflow: checkout app, checkout firmware at the pinned commit into the sibling path, `check_contracts`, `flutter analyze`, `dart format` check, `flutter test`, `flutter build apk --debug`; `docs/setup.md`; `README.md`.
- **Acceptance:** `check_contracts` passes at the pin and fails (non-zero, clear message) when the firmware is at another commit, when `contracts/` has local edits, when the directory is missing, and when the lock's CONTRACT_VERSION ≠ the file; CI green on an empty test; debug APK builds.
- **Tests:** tests for `check_contracts`/`bump_contract` against temporary git repos (Dart, run by `flutter test`); one trivial widget test.

## M2: Dart protocol layer

- **Goal:** a pure-Dart codec that passes every `app+board` vector.
- **Depends on:** M1.
- **Deliverables:** `tools/codegen/gen_registry.dart` → `lib/protocol/generated/registry.g.dart` (+ drift test); segments (split/reassemble per §2.1); header + TLV codec with §2.4 validation order, unknown-tag skipping, enum fallbacks; typed views (Capabilities, DeviceStatus, config entries, apps, assets, transfer); config value codec per key type; CRC-32 (incremental); SHA-256 via `crypto`; `app_icon_id`; mono1 icon encoder; transfer-scenario replayer.
- **Acceptance:** 100 % of cases in `messages.json` (121), `segments.json` (5 split + 15 reassemble), `config_values.json` (44), `crc32.json` (5), `app_icons.json` (7 ids + 2 icons), `transfer.json` (29 scenarios, app side byte-exact) pass; the suite fails if any vector file's `contract_version` ≠ the lock or an `app+board` file is not loaded; codegen drift test passes.
- **Tests:** the vector suite; unit tests for edge cases not covered by vectors (unknown enum values, forward-compat unknown messages/keys).

## M3: Fake board, capabilities-driven settings, config, seen apps

- **Goal:** the app works end to end against the fake board without hardware.
- **Depends on:** M2; fake board runnable from the pinned firmware (`--no-screen`).
- **Deliverables:** `BoardLink` with `TcpLink` and `BleLink` (universal_ble); `BoardSession` (capabilities first, compat gate, req_id matching, events, reconnect hooks); devices screen (scan "epager-XXXX" / service UUID, pair, connect, forget; "fake board (TCP)" entry in debug builds); status (battery, power, notif count, OTA state); settings built from Capabilities + `CONFIG_GET` (filters, quiet hours, display, language, clock/temp unit), `CONFIG_SET` with `expected_revision` and conflict handling, `CONFIG_CHANGED` refresh, reset; time sync on connect; seen apps list with paging, allow/block/default, forget; app-icon reconciliation hook (upload itself in M4); `tools/fake_board_run` helper; `PlatformFeatures` (forwarding UI only where supported; iOS explainer text, widget-tested with a fake iOS platform).
- **Acceptance:** integration tests pass against the fake board: config round trip incl. revision conflict, unknown-key handling, apps policy change emits `CONFIG_CHANGED`, time sync updates `time.tz_offset_min`; widget tests show/hide sections for Paper, synthetic LCD, older minor, different major ("update firmware/app" banner, writes disabled); BLE path compiles and is exercised manually against `fake_board --ble` if a phone is available (else listed as not verified).
- **Tests:** integration (TCP), widget, unit for the settings schema builder.

## M4: Transfer engine and app icons

Scope cut on 2026-11-30 (user decision): image upload moved to M9; app icons accepted as they are.

- **Goal:** upload app icons with progress and resume.
- **Depends on:** M3.
- **Deliverables:** transfer engine (window, chunk size from `max_chunk` and link MTU, resume with `prefix_crc32` check and restart, abort, retry after disconnect); app-icon rendering for the board's `app_icon` format (`mono1`, `rgb565a8`); app-icon upload (Android small icon / launcher icon via Kotlin → Dart) on `APP_SEEN` and reconciliation with `ASSET_LIST`.
- **Acceptance:** `app_icons.json` and `rgb565a8_icons` vectors pass; integration: icon upload in the board's format, `IMAGE_INVALID` leaves the session usable, forget removes the icon; unit: window limit, lost chunk, resume with matching and mismatching prefix CRC, refusals at each step.
- **Tests:** unit, contract vectors, integration (TCP).

## M5: Android forwarding and onboarding

- **Goal:** Android forwards notifications reliably in the background.
- **Depends on:** M3 (M4 for icons).
- **Deliverables:** spike first (background engine + BLE plugin without an Activity; record result); Kotlin `NotificationListenerService`, foreground service (`connectedDevice`), cached FlutterEngine, CDM association + presence, battery-optimisation guidance; onboarding flow (Bluetooth permissions, notification access, POST_NOTIFICATIONS, CDM, battery); forwarding pipeline (filters, truncation, key hashing, category/priority/flags mapping, remove/clear, re-sync on reconnect); per-app forwarding filter UI; send-test-notification; connection status; auto-reconnect; redacting logger.
- **Acceptance:** unit tests for mapping/truncation/filters; integration: notifications posted via the Dart pipeline reach the fake board (console shows the NotificationEvent; `NOTIF_POST_RSP.shown` matches board filters); Android instrumentation or manual test of the listener on an emulator; hardware items H4/H5 listed with procedures; no notification content in logs (test greps log output).
- **Tests:** unit, integration (TCP), Kotlin unit tests where logic lives in Kotlin.
- [Companion device follow-up](milestone-notes/M5.md#companion-device-setup-2026-12-13) uses the selected board's Bluetooth address for Android association.
- [Android passkey follow-up](milestone-notes/M5.md#android-passkey-entry-2026-12-13) gives the system pairing prompt time for passkey entry.

## M6: OTA

- **Goal:** safe firmware update over BLE.
- **Depends on:** M4 (transfer engine); a public releases location (PLAN §8 Q6) and the release layout in the contract (CR-6).
- **Deliverables:** `FirmwareSource` for GitHub Releases (REST API on demand, manifest, HTTPS download, size + SHA-256 check, pre-releases only in developer mode) and a local-file source for developer mode; image check (ESP app image header, Secure Boot V2 signature block present) with developer-mode override; version display (running vs available, semver); phone + board battery gates; OTA screen (progress, measured ETA, keep-app-open warning, failure messages per status code); reboot, reconnect, `ota_state` follow-up (updated / rolled back).
- **Acceptance:** GitHub source unit-tested against recorded API responses (no network in tests), wrong SHA-256/size refused; integration against the fake board: install path, `VERSION_REJECTED`, `LOW_BATTERY` (start and finish), `SIGNATURE_INVALID`/`IMAGE_INVALID`, disconnect + resume, rollback reported (fake board console states); unsigned image blocked unless developer mode is on; incompatible-major board can still be updated. Hardware H6 listed.
- **Tests:** unit (image check, semver, gates), integration (TCP), widget (messages).

## M7: Benchmark and hardware verification

- **Goal:** measured numbers instead of guesses.
- **Depends on:** M3 (M6 for OTA timing).
- **Deliverables:** benchmark screen: MTU, PING round-trip latency, PING echo throughput, one-way upload throughput via a transfer that is aborted at the end (no install), KB/s, shareable text report; `docs/hw-results.md` template; the measured rate feeds ETA defaults per device (stored locally); hardware verification notes formatted for the firmware's `docs/hw-checklist.md` (handed to the user).
- **Acceptance:** benchmark runs against the fake board over TCP and BLE (laptop) and reports KB/s; hardware items H1-H7 have procedures and, where hardware was available, results.
- **Tests:** unit for the rate calculator; integration smoke against the fake board.

## M8: iOS (blocked until a Mac is available)

- **Goal:** the same app on iOS, without notification forwarding (ANCS does that).
- **Depends on:** a Mac with Xcode; Apple developer team; M3-M7.
- **Deliverables:** `flutter create --platforms=ios .`; Info.plist (`NSBluetoothAlwaysUsageDescription`), bundle ID; iOS onboarding (Bluetooth permission, pairing with the board's passkey, the verified steps to enable notification sharing); fixes for iOS BLE differences (OS-managed MTU, OS-driven pairing); CI job on a macOS runner (if wanted); hardware tests H1-H3, H6-H7 on an iPhone.
- **Acceptance:** builds and runs on an iPhone; settings, apps, assets, OTA and benchmark work against the fake board (`--ble`) and the real board; no screen offers notification forwarding; ANCS steps in the app match what was observed on the device.
- **Tests:** existing suites on macOS; widget tests for iOS onboarding; hardware results in the notes.

## M9: Image assets (deferred from M4)

- **Goal:** convert and upload backgrounds and other images, with progress, resume and a measured ETA.
- **Depends on:** M4 (transfer engine); M7 for measured-rate ETA defaults (until then, ETA only after a rate has been measured in the same upload).
- **Deliverables:** converters (mono1 with threshold/Floyd-Steinberg, rgb565 when defined, ESPA container) driven by `asset_support`/display; upload UI with preview, size, measured rate/ETA, progress, cancel; asset list/delete, storage info; pickers for the asset-backed config keys (theme, font, background ids, hidden until then).
- **Acceptance:** golden-byte tests for the converters; integration: upload a background, kill the TCP link mid-way, reconnect, resume from the acked/journaled offset and install; restart on `prefix_crc32` mismatch; `NO_SPACE`/`TOO_LARGE`/`IMAGE_INVALID` shown as clear messages; no ETA shown before a rate has been measured.
- **Tests:** unit, golden, integration (TCP), widget.

## M10: Demo board

- **Goal:** without a board, a release build can open a simulated one and use every finished feature, and always says it is simulated (store reviewers, people deciding to buy).
- **Depends on:** M3-M5.
- **Deliverables:** `DemoEndpoint` and a `DemoBoard` simulator in `lib/features/demo/` (this app's codec and registry; Paper and LCD Capabilities mirroring the contract's vectors, without OTA; config with validation, revisions, conflicts and reset; seen apps with seed entries, policies, eviction and forget removing the icon; asset transfer; notification filters of protocol.md §6.3 with APP_SEEN); "Try without a board" entries on the boards screen in every build; a banner on the demo board's screen; a "Received by the demo board" card; never remembered as a known board; [Google Play reviewer access instructions](store-listing.md#google-play-console).
- **Acceptance:** unit tests through `BoardSession` for both variants (config, apps, transfer, notifications, quiet hours, reconnect); Android forwarding reaches the demo board through the normal pipeline; widget tests: the demo entries appear with developer features off, the banner shows, the board is not remembered, LCD shows backlight settings and Paper does not.
- **Tests:** unit, widget.


## M11: Saved Wi-Fi networks and paired phones

- **Goal:** manage a board's stored Wi-Fi profiles and paired phones from the app (contract request N-7).
- **Depends on:** M3 and M10, and firmware contract 0.19.0 merged to firmware main.
- **Deliverables:** verified pin and regenerated tables, typed Config requests, capability-gated screens accessible from Status, Android device name registration, reconnect suppression after self-forget, simulated board support and English and Vietnamese strings.
- **Acceptance:** the saved network list follows board order, reports the join state and supports adding and forgetting profiles. Bond management marks this phone, confirms removal, and gives Android Bluetooth instructions after self-forget. Older firmware keeps its existing settings and hides unavailable screens. Contract vectors, demo, widget and TCP fake-board checks pass. Real BLE checks are recorded in PLAN §9.
- [Wi-Fi dialog follow-up](milestone-notes/M11.md#wi-fi-dialog-follow-up-2026-12-11) adds optional Android Wi-Fi scanning, field spacing and a password visibility button.
- [App settings follow-up](milestone-notes/M11.md#app-settings-follow-up-2026-12-08) adds local language and theme controls to the Boards screen.
- [Bluetooth unpairing follow-up](milestone-notes/M11.md#android-bluetooth-unpairing-2026-12-13) adds automatic phone-side bond removal for associated boards on Android 16 and newer.


## Future work (not scheduled)

Ideas that are not milestones yet. Each needs a plan and the user's approval before it becomes one.

### Boards running forked firmware (noted 2026-12-08)

Today a fork works if it keeps the ePager service UUID or the `ePager-` name prefix and the same contract major: the UI is driven by Capabilities and the config keys the board returns, and unknown messages, tags, keys and enum values are skipped. Gaps:

- **Firmware updates:** `GithubFirmwareSource` only reads `tdpi95/epager-firmware` (`lib/features/ota/firmware_source.dart`) and matches by `board_id`, so a fork's board gets "no image for this board". Only a local file works, and only in developer mode. Option: a configurable firmware source (per board, or announced by the board), with the trust model written down (the board checks the signature key; the app only checks that a signature block is there).
- **Unknown board types:** a `variant` not in the registry shows as `unknown`, with the default icon and labels.
- **Clock faces:** built-in face names, options and previews are generated from the pinned firmware for `paper` and `lcd` only. A new board type gets no previews, and faces a fork adds are not listed. Option: the board reports its faces (and maybe small previews) itself. That is a contract change: write it in `docs/contract-requests.md` first.
