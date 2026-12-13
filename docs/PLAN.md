# ePager app: plan

Status: **approved 2026-10-12**; M1-M5 done (M4 cut to app icons on 2026-11-30, image upload moved to M9; see docs/MILESTONES.md). Built against the firmware commit and CONTRACT_VERSION pinned in `contracts.lock`.

## 1. Scope

**iOS is deferred until a Mac is available (user decision, 2026-10-12).** M1-M7 build and verify Android only; the `ios/` folder is created in M8 (`flutter create --platforms=ios .`). The Dart layers (protocol, session, settings, assets, OTA) stay platform-neutral so iOS adds onboarding, Info.plist and hardware tests rather than new logic. The iOS rule "never claim to send notifications" is still coded in M3/M5 (one `PlatformFeatures` switch, covered by widget tests) so it cannot be forgotten.

|  | Android | iOS |
| --- | --- | --- |
| Scan, pair (bonded, LE Secure Connections passkey), reconnect | yes | yes |
| Capabilities-driven settings, config read/write, time sync | yes | yes |
| Seen apps + per-app allow/block (board policy, also applies to ANCS) | yes | yes |
| Battery/status, asset upload, app icons, firmware OTA, benchmark | yes | yes |
| Notification forwarding (`NOTIF_POST`/`REMOVE`/`CLEAR`) | yes | **no** (board uses ANCS directly) |
| Phone-side per-app forwarding filter, send-test-notification | yes | no |

What the contract (0.13.0) gives the app, read from `../epager-firmware/contracts`:

- GATT service `a08a0001-…` with Capabilities (read, unencrypted), Config, Notification, Transfer, Status (encrypted + bonded), plus standard Battery and Device Information.
- Framing: 1-byte segment header, 4-byte message header, TLV body; all numbers in `registry.json`.
- Config keys include language, orientation, display power/brightness, notification filters, quiet hours, number masking (`display.mask_numbers`), clock and temperature units, theme/font/background ids, and weather controls; the app shows only keys the connected board actually returns.
- Wi-Fi boards save up to three network profiles through `WIFI_SET`; adding or updating a profile makes it most recently used, while a fourth distinct profile evicts the least recently used one.
- Transfer protocol with resume, `prefix_crc32`, ack window; assets: `background`+`mono1` (stable), `app_icon`+`mono1` (stable), `font_v1`/`theme_v1` (provisional), LCD formats deferred.
- TCP development transport (protocol.md §10) to the fake board, which runs the real C core.

## 2. Architecture

```
            ┌──────────────── Flutter UI (features/*) ─────────────────┐
            │ onboarding · devices · settings · apps · assets · ota ·  │
            │ benchmark · forwarding (Android)                          │
            └───────────────┬──────────────────────────────────────────┘
                            │ Riverpod providers
            ┌───────────────▼──────────────┐
            │ BoardSession (one per board) │  capabilities, compat check, request/response by
            │                              │  req_id + channel, events stream, config cache,
            │                              │  transfer engine, reconnect policy
            └───────────────┬──────────────┘
            ┌───────────────▼──────────────┐
            │ protocol/ (pure Dart)        │  segments, header, TLV codec driven by the
            │                              │  GENERATED registry tables, typed messages
            └───────────────┬──────────────┘
            ┌───────────────▼──────────────┐
            │ BoardLink (interface)        │  read(char) · write(char, bytes, withResponse) ·
            │   BleLink  (universal_ble)   │  notifications(char) · mtu · state
            │   TcpLink  (fake board)      │
            └──────────────────────────────┘
Android only:  Kotlin NotificationListenerService ─┐
               Kotlin ForegroundService (connectedDevice) ── hosts the cached FlutterEngine
               Kotlin CDM association / presence ──┘  ⇄ MethodChannel/EventChannel ⇄ Dart forwarding
```

Key points:

- **One protocol implementation (Dart).** The C core and the Dart code are the two independent implementations; the shared vectors arbitrate. Kotlin never encodes protocol messages.
- **Table-driven codec.** `tools/codegen/gen_registry.dart` turns `registry.json` + `gatt.json` into `lib/protocol/generated/registry.g.dart` (message/field tables, enums with fallbacks, bitmasks, config keys, limits, status codes, UUIDs). One generic TLV encoder/decoder validates in the exact order of protocol.md §2.4 and produces the vectors' _logical_ form; typed wrappers (`Capabilities`, `DeviceStatus`, `ConfigEntry`, …) are thin views over it. A test fails if the generated file differs from what the pinned registry produces (drift check).
- **Transport abstraction.** `BoardLink` hides BLE vs TCP, so everything above it runs in CI against the fake board. Reassembly is per characteristic and direction; requests are matched by `req_id` on the request's channel; events are routed by type.
- **Android background forwarding: one cached FlutterEngine.** The foreground service owns a `FlutterEngine` kept in `FlutterEngineCache`; the Activity attaches to that same engine. So the UI and the background forwarding share one Dart isolate, one BLE connection and one session. The NotificationListenerService hands notifications to Dart (buffering a few while the engine starts); Dart filters, truncates (`text` fields on UTF-8 boundaries, `key` hashed when >64 bytes), maps category/priority/flags and sends `NOTIF_POST`. Fallback if the BLE plugin misbehaves without an Activity: a thin Kotlin GATT transport behind the same `BoardLink` (bytes only, still no protocol in Kotlin).
- **iOS:** foreground app only; no `bluetooth-central` background mode in v1 (OTA asks the user to keep the app open; resume covers interruptions).
- **Capabilities-driven UI.** A settings schema is built at runtime from: the config keys the board returns in `CONFIG_GET` (unknown keys hidden), their registry metadata (type, enum, range, bitmask), feature bits (e.g. `climate` → temp unit is meaningful), `variant` and `display`. Only keys known to the app's registry get an editor; nothing is shown for features not advertised.
- **Compatibility gate.** Contract major differs → session is read-only except `XFER_*` firmware update; message says "update firmware" (board older) or "update app" (board newer). Same major, different minor → work normally, ignore unknowns (protocol.md §9, compatibility.md).
- **Assets.** Pure-Dart conversion (`image` package): e-paper → scale/crop to the required size (from `asset_support` width/height, else display size), Floyd-Steinberg or threshold → `mono1`; LCD → `rgb565` LE at display resolution (once the contract defines it). ESPA 16-byte container. Transfer engine: `XFER_BEGIN` → compare `prefix_crc32` (restart on mismatch) → windowed chunks (never more than `ack_window` in flight, chunk ≤ `max_chunk` and ≤ link payload) → `XFER_FINISH`. Progress and ETA from the **measured** rate of the current transfer.
- **App icons (§6.4).** Android: on `APP_SEEN` and after connect (reconcile `APPS_LIST` vs `ASSET_LIST`), render the notification small icon (Kotlin gives an ARGB bitmap of the icon) → alpha ≥ 50 % black → `mono1` at the advertised size; id = first 16 bytes of SHA-256(app_id), hex.
- **OTA.** Show running version (Capabilities / Device Information) and the available one from **GitHub Releases** of a public repo (§8 Q6): the app calls the GitHub REST API on demand only (no background polling; unauthenticated, 60 requests/hour/IP is plenty), picks the asset for the board's `board_id`/`variant` by a naming rule or manifest agreed in the contract (CR-6), downloads it over HTTPS, checks size and SHA-256 against the manifest, then compares semver with the running version. Pre-releases only in developer mode. Gates before `XFER_BEGIN`: phone battery (`battery_plus`, at least 20 % or charging), compat, image check (ESP app image header + Secure Boot V2 signature block present; developer mode needed to skip). The board battery gate is the board's own `LOW_BATTERY` answer to `XFER_BEGIN` (its threshold is board-defined and not in the registry), shown with the board's level; `LOW_BATTERY` at `XFER_FINISH` keeps the data for a retry once plugged in (M6). The board's own gates (`VERSION_REJECTED`, `LOW_BATTERY`, `SIGNATURE_INVALID`, …) are mapped to clear messages. After `OK` the board reboots; the app reconnects and follows `ota_state` (`pending_verify` → `updated` or `rolled_back`).
- **Privacy.** A `Log` wrapper with `redact()` for content; no analytics/crash SDKs. INTERNET is used only to fetch firmware releases from GitHub; requests carry no user or notification data (only the standard HTTP headers to `api.github.com` / the release download host).

### Libraries (to be re-verified against the installed versions in M1)

| Need | Choice | Why |
| --- | --- | --- |
| BLE | `universal_ble` (2.3.0, BSD-3-Clause, navideck.com) | Maintained (releases every few weeks), explicit pair/isPaired on Android and iOS, write without response, notifications, MTU request on Android |
| State | `flutter_riverpod` 3 (dependency injection only; per-board state is a `ChangeNotifier`) | Easy overrides for fake links in tests |
| Navigation | `Navigator` (M3: `go_router` not needed for three screens) | Fewer dependencies |
| Storage | `shared_preferences` (known boards and app language/theme preferences) |  |
| Localisation | `flutter_localizations` + gen-l10n (en, vi) | App settings can override the phone language. |
| Images | `image` | Pure Dart decode/resize/dither, testable on the VM |
| Hashes | `crypto` (SHA-256); CRC-32 own (vector-tested, incremental) |  |
| Permissions | Bluetooth: `UniversalBle.requestPermissions` (M3); `permission_handler` only if M5 needs it; Kotlin for notification access, CDM, battery optimisation |  |
| Phone battery | `battery_plus` | OTA gate |

## 3. Key decisions

| # | Decision | Reason | Alternatives |
| --- | --- | --- | --- |
| A1 | **Flutter** | One codebase for all UI and the protocol; BLE plugins are mature; the hard platform parts (Android listener/FGS/CDM) are a small Kotlin module either way; iOS needs no background work since ANCS is OS-level | Native Kotlin + Swift: best BLE/background control but two UIs and two protocol implementations. Kotlin Multiplatform: shared protocol, native UIs, more setup. Flutter is right **provided** the background BLE spike in M5 passes; the fallback (Kotlin transport) is contained |
| A2 | `universal_ble` | Free (BSD-3), maintained, explicit pairing API | `flutter_blue_plus` 2.x: capable, but since 2.0.0 its **FlutterBluePlus License requires a paid commercial licence for for-profit use**; pinning the old 1.x line means no fixes. `flutter_reactive_ble` 5.6.0 (BSD-3, maintained, Philips Hue): no pairing API, the second choice. `bluetooth_low_energy` 6.2.1 (MIT): last release 8 months ago, pairing not documented |
| A3 | Dart owns BLE + protocol on both platforms; Android background via a cached FlutterEngine in a foreground service | One protocol implementation, one connection, vectors cover it | Kotlin protocol copy for forwarding (two implementations to keep in sync) |
| A4 | Codegen from `registry.json` (+ `gatt.json`), not from `schemas/` | protocol.md: registry is the highest authority, schemas are generated from it. Dart's `json_schema` (5.2.2) documents Draft 7 only, not 2020-12 | Hand-written models validated against schemas |
| A5 | Strict pin: firmware HEAD == locked commit, `contracts/` clean | As requested; reproducible vectors | Pin only the `contracts/` tree hash (fewer re-pins while firmware moves; see §8 Q4) |
| A6 | `tools/check_contracts`, `bump_contract` in POSIX shell (git only); codegen in Dart | Smallest dependencies | Python (would need a venv in the app repo) |
| A7 | Two filter layers on Android: phone-side forwarding filter (never leaves the phone) and board-side policy (`APPS_SET_POLICY`, also covers ANCS) | Privacy: a blocked app's content never reaches the board; the board list is the cross-platform one | Board policy only |
| A8 | Integration tests are Dart VM tests over TCP against the real fake board process; `integration_test` on an emulator only for a smoke flow | Fast, runs on Linux CI, no phone needed | Emulator-only tests |

## 4. Android details

- Optional Wi-Fi scanning uses `ACCESS_WIFI_STATE` and `CHANGE_WIFI_STATE`. Only tapping Scan nearby networks requests coarse and fine location for Wi-Fi. Precise access is required to scan. Manual entry remains available.
- Permissions: `BLUETOOTH_SCAN` (neverForLocation), `BLUETOOTH_CONNECT` (API 31+); legacy `BLUETOOTH`/`BLUETOOTH_ADMIN` with `maxSdkVersion 30` (BLE scanning also needs location through API 30); `POST_NOTIFICATIONS` (33+, for the FGS notification); `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_CONNECTED_DEVICE` (34+); notification access via the system settings screen; `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` only as guidance (open the settings page, Play policy).
- CDM: `associate()` with a `BluetoothLeDeviceFilter` on the ePager service UUID (fallback name prefix `ePager-`, case-insensitive); `startObservingDevicePresence` (API 31+) to restart the service when the board comes in range. `TODO(verify)`: exact FGS-from-background exemptions per API level, and CDM behaviour on API 33/34/35/36.
- minSdk **26** (user decision); target/compile SDK = what Flutter 3.47.7's template sets (check in M1).
- Forwarding rules: **every app is forwarded by default** (user decision); the user turns apps off in the phone-side filter. Independent of the app choice, these are skipped by default (configurable): our own notifications, ongoing/foreground-service ones (music, navigation), group summaries (their children are sent instead); `onNotificationRemoved` → `NOTIF_REMOVE`; listener reconnect → `NOTIF_CLEAR` then re-post active notifications. Category mapping Android → registry `category` and importance → `priority` documented in code with a table test.
- Auto-reconnect: exponential back-off while the service runs; CDM presence events short-cut it.

## 5. iOS details (deferred to M8)

- `NSBluetoothAlwaysUsageDescription`; no background modes in v1.
- Onboarding explains: put the board in pairing mode, pair from the app (passkey shown on the board), then enable notification sharing for the accessory in iOS Settings. **The exact iOS wording and location** ("Share System Notifications" under Settings → Bluetooth → (i)) is unconfirmed: only an unanswered Apple forum thread was found. It is hardware test H3 and the UI text is a `TODO(hw-verify)`.
- The app never shows notification-forwarding UI on iOS; a short "notifications come from iOS directly" explainer instead.

## 6. Testing

- Unit: codec, segments, CRC-32, config value codec, app_icon ids/icons, transfer engine (replaying `transfer.json` scenarios: encode the app's requests byte-exact, decode the board's answers), converters (golden byte outputs), Android mapping tables.
- Contract vectors: a single `test/contract/` suite loads every `app+board` file from `$EPAGER_FIRMWARE_DIR/contracts/test-vectors` and fails if the file's `contract_version` ≠ lock.
- Widget: settings built from sample Capabilities (Paper, a synthetic LCD, an older-minor and a different-major board), onboarding flows with mocked platform channels.
- Integration (fake board over TCP): connect, capabilities, config round trip with `CONFIG_CHANGED`, seen apps + policies, asset upload with forced disconnect and resume, OTA with refusals and rollback (console-injected states), benchmark sanity.
- Hardware: §9 list, results recorded in `docs/milestone-notes/` and fed to the firmware's `docs/hw-checklist.md` (as text for the user; this repo never edits the firmware repo).

## 7. Risks

| Risk | Mitigation |
| --- | --- |
| Firmware repo private: OTA download and CI checkout | Public releases repo for OTA (§8 Q6); deploy key/PAT for CI (§8 Q3) |
| Pinned firmware commit not pushed yet | `check_contracts` warns when the pin is not on the remote; CI fails clearly |
| iOS deferred: platform-neutral Dart code may still hide iOS-only surprises (CoreBluetooth pairing, OS-managed MTU, ANCS coexistence) | Keep platform code behind `BoardLink`/`PlatformFeatures`; M8 budgets time for fixes |
| Firmware repo may be private: CI checkout needs credentials | Deploy key / fine-grained PAT secret (§8 Q3) |
| Background BLE on Android (FGS rules, OEM killers, plugin needing an Activity) | M5 starts with a spike; Kotlin transport fallback |
| Strict pin churn (firmware commits often) | Bump tool; option to pin the `contracts/` tree (§8 Q4) |
| `universal_ble` gaps (iOS MTU is OS-managed; Android 14+ ignores repeat MTU requests) | Read the negotiated MTU, segment to it; benchmark measures real numbers |
| Provisional/deferred asset formats (font, theme, LCD) and missing config keys | UI hides them until the contract defines them; requests in `docs/contract-requests.md` |
| GitHub API changes or rate limits | Small `FirmwareSource` interface; a static manifest URL can replace the API later |
| Fake board build in CI (cmake, ninja; LVGL download unless the core-only lib is used) | Use `--no-screen` (core lib); cache `build/sim`; verify in M3 |
| iOS app + ANCS on one link; board allows one connection at a time | Hardware test H2; if the app cannot connect while ANCS is active, document and adapt |

## 8. Open questions for you

Answered 2026-10-12:

- Q1 Flutter: stable **3.47.7** (Dart 3.13.5) installed at `~/development/flutter` (shallow clone of the `stable` branch), on PATH via `~/.bashrc`. Android cmdline-tools 16111833 installed into `~/Android/Sdk/cmdline-tools/latest`; `flutter doctor` Android toolchain OK.
- Q2 iOS: deferred until a Mac is available (M8).
- Q3 App repo: this directory (`epager-app`, sibling of `../epager-firmware`).
- Q6 OTA source: **GitHub Releases** (details and the open part in Q6 below).
- Q8 Android minSdk **26**.
- Q9 Android forwarding: **all apps by default**; the user turns apps off.
- Q7 BLE library: **universal_ble** (flutter_reactive_ble as the fallback).
- Q10/Q11: brightness and background stay **hidden** until the contract has them; LCD gets only what its Capabilities and config keys advertise.
- Q12 App UI in **English and Vietnamese** (gen-l10n, `lib/l10n/`).
- Q13 Clock faces (contract 0.15.0): `clock_faces.json` is an `app+board` vector file, so installing
  and customising faces in the app needs a face parser/evaluator and a gallery client. **Not
  scheduled; needs a milestone.** The `bytes` config type is supported (a hex `String` in Dart).
  Since the 0.18.0 pin (2026-11-16, user request "built-in faces only, gallery later"): Settings has
  a **Clock face selector** (`ui.clock_face_id`) on boards whose `asset_support` lists `clock_face`,
  offering Classic (`""`), the ids `CAPABILITIES.builtin_face` lists (0.16.0) and the face in use if
  it is none of those. Names come from the pinned firmware's `components/ui_common/faces/*/face.json`
  (`tools/codegen/gen_builtin_faces.dart` → `lib/features/clock_faces/builtin_faces.g.dart`, drift
  checked by `flutter test`); an unknown id shows as itself. Since 2026-12-07 the selector is its own
  screen (Settings → Clock face) with a preview of each face: PNGs rendered by the pinned firmware's
  simulator (`tools/codegen/gen_face_previews.py` → `assets/clock_faces/<board>/`, drift checked by
  `flutter test`); a face without a preview (installed, or newer than the app) gets a placeholder.
  The same screen edits the **options of the face in use** (`ui.clock_face_opts`, toggles, choice
  menus, colour swatches) in a bottom sheet with a live preview: tapping a face uses it and, if it
  has options, opens the sheet; tapping the face in use opens it again (faces with options carry a
  tune icon). Nothing above the grid changes with the face, so switching faces never moves it. from the face sources' `options`, per board only those the board's
  elements use (`visible_if` / `colour_option`; e.g. Big's digit colour is LCD only). A change
  rewrites only its own pair and keeps the others; after a face write the app re-reads
  `ui.clock_face_opts`, which the board loads for the new face (integration-tested against the fake
  board). The previews are at 10:10, one per combination of the options a board uses (46 PNGs,
  ~280 KB; a face over 64 combinations gets its default only): the face in use (its tile, a larger
  preview in the options sheet, the Settings row) is shown with its stored options, the others with
  their defaults. Still not done: installing faces, the gallery,
  options of installed faces, `clock_faces.json`.

Answered 2026-11-30 (M10, demo board; the user chose the plan's defaults):

- Q14 Code sharing with the test `MemoryBoard`: the plan's default was a shared core. **Not done**:
  `DemoBoard` behaves like a board for people (APP_SEEN on a new app, live counts, real filters),
  which would change what the existing tests see; `MemoryBoard` stays a separate test fixture with
  its failure knobs. Only the variant default config is computed the same way in both.
- Q15 Variants: **Paper and LCD** both offered.
- Q16 A plain-text **"Received by the demo board"** card on the demo board's Status tab.
- Q17 M10 done before M6 (M4 was closed first with a reduced scope).

## 9. What cannot be verified without hardware

- H1 BLE throughput, MTU and connection interval actually granted, per phone (benchmark screen), and the real OTA time for a full image.
- H2-H3 are iOS items, run in M8.
- H2 iOS: the app connecting while the system ANCS link is up; whether bonding from the app or from iOS Settings comes first; reconnection after the app is killed.
- H3 iOS: exact steps and wording to enable notification sharing for the accessory (ANCS).
- H4 Android: passkey pairing dialog (DisplayOnly board), CDM association dialog, presence events, background forwarding with the screen off for hours, OEM battery optimisations (test at least one Samsung/Xiaomi-class device), reconnect after board reboot, after OTA (verified on LCD 2026-12-06, H6) and when quiet hours end with `quiet.radio_off` (0.17.0; the app shows a quiet-hours note instead of an error while the window holds).
  `TODO(hw-verify)`: verify that Companion device opens the confirmation for an already-bonded
  Paper or LCD while the app's BLE connection is active. Cancel and retry, then confirm and check
  for presence callbacks after moving the board out of range and back.
  `TODO(hw-verify)`: during a fresh Android pairing, wait more than 10 seconds before entering the
  passkey and check that ePager stays connecting until the board connects. Check cancellation too.
- H5 Android small-icon rendering on the real 24x24 panel (firmware hw-checklist item 6). Also on the LCD: the launcher icon as 32x32 `rgb565a8` (adaptive icons come with the system mask; check that they look right with alpha kept) and the Paper's small icons from apps whose small icon is not a proper alpha silhouette (they come out as a black square).
- H6 OTA end to end over BLE with a signed release image. **Verified 2026-12-06 on LCD** (Android, debug build): download of a GitHub release on the phone (through GitHub's real redirect), transfer over BLE, reboot, reconnect of the bonded phone, and the app reporting the board updated. `TODO(hw-verify)` still open: the same on Paper, transfer time against H1, the rollback path (a build that fails its self-check), `LOW_BATTERY` at start and finish on battery, resume after walking out of range mid-transfer, a link dropped right at `XFER_FINISH` (the app sends it again when the board comes back unchanged), and the release build's network access (INTERNET permission).
- H7 Scan filter on the service UUID in the scan response (firmware D7) on Android and iOS.
- H8 `TODO(hw-verify)` On Android, check Wi-Fi scan permission timing on 11 and 12+, approximate
  and denied access, disabled Location and Wi-Fi, repeated scans and selection on a real phone.
  Android with 0.19.0 Paper and LCD (firmware hw-checklist item 90): check
  the device name from Android Settings and the board's Paired phones page, remove a second phone,
  and verify that self-forget delivers its acknowledgement before the BLE disconnect. Confirm that
  the app stays disconnected across a relaunch. `TODO(hw-verify)`: on Android 16 with a companion
  association, confirm the board disappears from Android Bluetooth settings and can be re-paired.
  With no association or on older Android, check the manual forget prompt and re-pairing after
  forgetting the board in Android Bluetooth settings. With Wi-Fi enabled, verify saved network
  order and eviction, open and password-protected joins, wrong-password and out-of-range status,
  and forget one/all.
- Everything above is first rehearsed against the fake board (`--ble` on the laptop where useful).
