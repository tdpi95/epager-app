# Contract change requests

Proposals from the app for `epager-firmware/contracts`. The app never edits the firmware repo: the
user reviews these, the change lands there (spec, registry, vectors, CHANGELOG in one commit), then
`tools/bump_contract` updates the pin here.

Status values: `draft` · `sent` · `accepted (contract x.y.z)` · `deferred` · `rejected`.

## CR-1: Brightness config key (deferred)
- **Need:** the app spec lists brightness. Contract 0.6.0 has no such key.
- **Proposal (additive, minor):** `display.brightness`, u8, 0-100, default board-defined,
  `variants: ["lcd"]` (an LCD backlight; Paper has no front light). Absent on boards without it,
  so the app hides the slider.
- **Question:** should it be gated by a feature bit instead of the variant list?
- **Outcome:** Deferred until the LCD board is chosen (backlight range and default unknown). No feature bit planned: hide the slider when the key is absent from `CONFIG_GET` (protocol.md §5).

## CR-2: Mascot selection (withdrawn)
- **Need:** LCD mascot choice (`pet.mascot_id`).
- **Outcome:** Withdrawn with contract 0.11.0: the mascot is dropped, and the `mascot_pack` asset type, `mascot_v1` format and the `mascot` and `interaction` feature bits are retired.

## CR-3: Background selection (accepted (contract 0.7.0))
- **Need:** choose an uploaded `background` asset. Today only `ui.theme_id` and `ui.font_id` exist;
  asset-formats.md says `theme_v1` may carry a background asset id, but `theme_v1` is provisional.
- **Proposal:** either `ui.background_id` (`str`, max 32, `""` = none), or confirm that backgrounds are
  selected only through a theme. The app needs one or the other to offer background upload as a setting.
- **Outcome:** `ui.background_id` (key 66, `str` max 32, `""` = none, all variants); wins over a theme's background. Offer it only when Capabilities lists `asset_support` for `background`. The Paper stores the key but does not draw backgrounds yet.

## CR-4: protocol.md header version (accepted (contract 0.7.0), editorial)
- `protocol.md` line 3 says "this text describes **0.5.0**" while `CONTRACT_VERSION` is 0.6.0 and §4/§5
  describe 0.6.0 additions. Suggest updating the line (no version bump).
- **Outcome:** Header now says 0.7.0.

## CR-5: Pairing mode before bonding (accepted (contract 0.7.0), optional)
- **Need:** onboarding wants to tell the user "press and hold BOOT to enter pairing mode" only when
  needed. `DEVICE_STATUS.pairing_mode` is on the encrypted Status characteristic, so it cannot be read
  before bonding.
- **Proposal (additive):** a Capabilities field `pairing_mode` (bool), or a flag in the advertisement.
  Without it the app always shows the instruction.
- **Outcome:** Capabilities tag 14 `pairing_mode` (bool). Absent on boards older than 0.7.0: show the instruction then. Capabilities has no notifications; read it again to see a change.

## CR-6: Firmware release manifest on GitHub Releases (accepted (contract 0.7.0))
- **Need:** OTA images come from GitHub Releases (user decision 2026-10-12). The app must find the
  right image for a board, show its version, and refuse anything unknown. Firmware CI and the app
  must agree on the release layout, so it belongs in the contract.
- **Proposal (additive, new file `contracts/releases.md` + `release-manifest.schema.json`):**
  - Tag `v<MAJOR.MINOR.PATCH>[-pre]`; GitHub pre-releases are offered by the app only in developer mode.
  - Assets: one signed image per board, `epager-<board_id>-<version>.bin`, plus `manifest.json`:
    `{ "version", "contract_version", "images": [ { "board_id", "variant", "file", "size",
    "sha256", "min_app_contract"? } ], "notes_url"? }`.
  - The app matches `board_id` from Capabilities, checks size + SHA-256, then runs the transfer; the
    board still verifies the signature (option A). An optional detached manifest signature can come later.
- **Depends on:** a **public** place for the releases (the firmware repo is private; PLAN §8 Q6).
- **Outcome:** `contracts/releases.md` + `release-manifest.schema.json` (adds `manifest_version: 1`; release versions have no build metadata), vectors `releases.json` (scope `app`: manifest validity and the refusal order). Public hosting still open.

## CR-7: Two reassembly edge cases without vectors (accepted (contract 0.7.0), vectors only)
Found while implementing §2.1 in Dart (M2). Neither changes the wire format; a vector each would pin
the behaviour for both implementations:
- A FIRST segment with SEQ ≠ 0 arriving while a message is in progress: the app reports **two**
  `SEGMENT_ERROR`s (the partial message, then the bad FIRST) and skips until the next FIRST.
- A zero-length write while already skipping after an error: the app ignores it silently (no second
  `SEGMENT_ERROR`), like any other non-FIRST segment in that state.
Proposed: add both to `segments.json` `reassemble` with whatever the C core does, so the two sides agree.
- **Outcome:** Vectors `first_nonzero_seq_mid_message` and `zero_length_while_discarding`. **App change needed:** the C core reports `SEGMENT_ERROR` for a zero-length write in every state, including while skipping (protocol.md §2.1).

## CR-8: Capabilities identity fields frozen across majors (accepted (contract 0.7.0))
- **Need:** protocol.md §4 says an app MUST NOT write anything but firmware updates to a board with
  another contract major, and SHOULD tell the user. To say "update firmware" or "update app" and to
  offer the right image, the app must read at least the board's contract version, name, `board_id`,
  variant and firmware version from a Capabilities value of **another** major. Today nothing
  promises that its header `ver` and these tags stay put.
- **App behaviour now (M3):** the header `ver` byte decides older/newer; the body is decoded
  best-effort with this app's tables (name and version shown only if that works).
- **Proposal (editorial + compatibility.md):** state that the message header layout, `CAPABILITIES`
  type `0x7E`, and its tags 1-5 (`contract_version`, `device_name`, `board_id`, `variant`,
  `firmware_version`) with their types are frozen across majors, like the GATT UUIDs.
- **Outcome:** protocol.md §9 and compatibility.md; the `XFER_*` firmware path and the GATT UUIDs are frozen too.

## CR-9: TCP transport constants and the name prefix in machine-readable form (accepted (contract 0.7.0))
- **Need:** "protocol numbers come only from the registry" (app AGENTS.md). The TCP development
  transport's `op` values (0-4), its 512-byte frame limit and default port 47800 (protocol.md §10),
  and the advertised name prefix `epager-` (gatt.json only has `complete_name:epager-XXXX` as text)
  are prose only, so the app keeps them as commented literals (`lib/ble/tcp_link.dart`,
  `lib/ble/ble_link.dart`).
- **Proposal (additive):** in `gatt.json`, `"tcp": {"default_port": 47800, "max_value": 512,
  "ops": {"read": 0, "write": 1, "write_without_response": 2, "notify": 3, "read_response": 4}}` and
  `"advertising": {"name_prefix": "epager-", ...}`; the app's codegen then emits them.
- **Outcome:** `gatt.json` `advertising.name_prefix` and `tcp` {`default_port`, `max_value`, `ops`} as proposed.

## Notices from the firmware

Changes the firmware made on its own (not requested here) that need app work. Same status values.

### N-1: Contract 0.9.0, Wi-Fi and weather on LCD (sent, 2026-10-14)
- **What changed (additive, firmware PLAN D60-D65, `contracts/CHANGELOG.md` 0.9.0):** the LCD board
  fetches the weather itself over Wi-Fi and shows it on its idle screen. Nothing of the protocol moves to
  Wi-Fi; the phone link stays BLE. A 0.8.0 app keeps working unchanged.
- **New in the contract:**
  - Feature bits `weather` (12) and `wifi` (13). Offer the settings below only when they are set.
  - `WIFI_SET` (20) / `WIFI_SET_RSP` (148) on Config: `ssid` (1-32 bytes), `password` (empty = open
    network, else 8-63 bytes; 1-7 answer `OUT_OF_RANGE`), `forget` (bool). The password is write-only:
    nothing returns it. Board rules and order: protocol.md §5; vectors `wifi.json`.
  - Config keys (LCD): `weather.enabled` (80, bool, default true), `weather.city` (81, str max 64,
    `""` = locate by the network's IP address), `weather.interval_min` (82, u16 15-240, default 30).
  - `DEVICE_STATUS` gains `wifi_state` (8: unconfigured, idle, connecting, connected, auth_failed,
    not_found, no_internet), `wifi_ssid` (9, absent when none stored) and `weather_state` (10: off,
    waiting, ok, stale, locate_failed, fetch_failed), notified on change.
- **App work suggested:**
  - A Wi-Fi screen: pick the network (the phone's own scan or typed), type the password, send `WIFI_SET`;
    show `wifi_ssid` and `wifi_state` (e.g. "wrong password" for `auth_failed`); a "Forget" action.
  - Weather settings: on/off, city (a search box; tip: the board geocodes with the board's `ui.language`,
    and "Hà Nội" in English finds only a village of that name, so prefer the name the user picks from
    suggestions), interval; show `weather_state`.
  - Privacy text: the city, or the network's public IP address, goes to Open-Meteo and ipinfo.io;
    weather data credit "Weather data by Open-Meteo.com" (CC BY 4.0).
  - iPhone users have no app: the board also offers a setup hotspot from its pairing screen (not part of
    the contract); the app may mention it.
- **Bump:** `tools/bump_contract` to 0.9.0; the app's Dart codec must pass the new vectors
  (`messages.json`, `config_values.json`; `wifi.json` is board-scope).

### N-2: Contract 0.10.0, saved Wi-Fi profiles (addressed 2026-10-15)
- **What changed (breaking while pre-1.0, firmware PLAN D90, `contracts/CHANGELOG.md` 0.10.0):**
  `WIFI_SET` now preserves up to three saved networks rather than replacing a single network. A new
  profile is most recently used, a fourth distinct network evicts the least recently used profile,
  and updating an existing profile refreshes its recency.
- **App protocol support:** `BoardSession.wifiSave` adds or updates a profile and
  `BoardSession.wifiForget` removes one named profile or all profiles. They retain the wire-level
  contract rule that absent or empty passwords mean an open network, and never expose a password.
- **Deferred UI scope:** the app does not yet have the Wi-Fi setup screen proposed in N-1. When that
  feature is scheduled, it must present profile changes accurately (including the three-profile
  limit/LRU eviction) and must not infer the complete saved-profile list from
  `DEVICE_STATUS.wifi_ssid`.
- **Verification:** `wifi.json` is board-scope; the app's typed-request test covers save, selective
  forget and complete forget, while the regenerated codec passes every app+board vector.

### N-3: Contract 0.10.1, `display.mask_numbers` (addressed 2026-10-16)
- **What changed (additive, firmware PLAN D91, `contracts/CHANGELOG.md` 0.10.1):** config key 10
  `display.mask_numbers` (bool, default off, both variants). The board draws every number of 4 or more
  digits (digits may be joined by one `.` or `,`) as `****` in a card's title, subtitle and body. It is
  draw-time only; the board stores the notification unchanged.
- **App support:** the key appears as a toggle in the Notifications settings section (it is shown only
  when the board returns it). It is board-wide: every app's cards are masked.
- **App-side extra (no contract change):** the Android forwarder can mask per app before `NOTIF_POST`
  (`lib/features/forwarding/number_mask.dart`, same rule as the board). Masked apps never send the
  digits to the board at all; other apps stay unmasked unless the board-wide key is on. The app name
  is not masked. The choice is a phone-side preference (`forwarding_masked_apps`), like the blocked
  apps. iOS gets notifications through ANCS, so only the board-wide key applies there.
- **Verification:** `config_values.json` key 10 vectors pass; unit, forwarder and widget tests cover
  the masker (the contract's examples), per-app masking, re-posting on change, persistence and the
  toggle.
- **Test notification (app-side, 2026-10-16):** "Send a test notification" accepts custom title and
  text. With notification access and the post permission it posts a real Android notification on the
  `epager_test` channel; the listener reports it (`selfTest`) and it goes through the normal pipeline,
  so phone-side filters and per-app masking apply (the only own-app notification that is forwarded).
  Without those permissions it posts to the board directly, as before.

### N-4: Contract 0.11.0, rename to ePager (addressed 2026-10-16)
- **What changed (BREAKING pre-1.0, firmware PLAN D92, `contracts/CHANGELOG.md` 0.11.0):** the project is
  ePager; variants are `paper` (was `epager`) and `lcd` (was `pettify`); advertised name prefix
  `epager-`; the mascot asset type/format and the `mascot`/`interaction` feature bits are retired.
  Wire numbers do not move.
- **App support:** registry regenerated; scanner filters on the service UUID plus the `epager-` prefix;
  UI decides from Capabilities, not variant names. Firmware release assets are named
  `epager-<board_id>-<version>.bin` (relevant when OTA is built, M7).

### N-5: Contract 0.12.0, an app's icon is deleted with the app (addressed 2026-10-17)
- **What changed (behaviour only, firmware PLAN D100/D101, `contracts/CHANGELOG.md` 0.12.0):** when an
  app leaves the board's seen list (`APPS_FORGET`, or eviction for a new app) the board deletes its
  `app_icon` and version tag. No new message or field.
- **App support:** the app keeps no "uploaded" cache. After connecting it compares `APPS_LIST` with
  `ASSET_LIST` and uploads the missing icons; `APP_SEEN` always uploads that app's icon (protocol.md
  §6.4). After forgetting apps the controller re-reads `ASSET_LIST`, so the icon marks follow the board.
- **Verification:** `app_icons.json` `removal` is board-scope; the integration test forgets an app,
  sees its icon vanish and uploads it again on the next `APP_SEEN`.

### N-6: Contract 0.13.0, the product is written ePager (addressed 2026-10-19)
- **What changed (BREAKING pre-1.0, `contracts/CHANGELOG.md` 0.13.0; also 0.12.1, behaviour only):** the
  advertised names are `ePager` / `ePager-XXXX` (were `epager` / `epager-XXXX`; `gatt.json`
  `advertising.name_prefix` is `ePager-`). UUIDs, service name `epager`, release asset names and
  identifiers do not move. 0.12.1 changes two defaults: `weather.interval_min` 60 (was 30) and
  `display.idle_off_s` 60 (was 300); stored values stay.
- **App support:** registry regenerated (new defaults come from it, nothing is hard-coded); board names
  are matched case-insensitively, so boards flashed before 0.13.0 are still found
  (`boardNamePrefix` in `lib/ble/ble_link.dart`). Display strings, Android labels and docs say ePager.
- **Verification:** all `app+board` vectors pass against the pinned commit; `messages.json` carries the
  new `device_name` values.

### N-7: Contract 0.19.0, saved networks and paired phones (sent, 2026-12-03)
- **What changed (additive, firmware milestone M9, `contracts/CHANGELOG.md` 0.19.0, notes
  `docs/milestone-notes/M9.md`):** the phone can read the board's saved Wi-Fi network names and list, name
  and forget the paired phones. The board's Paired phones page shows the name a phone gave instead of
  "Phone N". An 0.18.0 app keeps working; a board older than 0.19.0 answers the new requests with
  `ERROR UNKNOWN_MESSAGE`. Firmware branch `m9-paired-phones`, not on `main` yet: pin only after the merge.
- **New in the contract (all on Config):**
  - `WIFI_LIST` (21) / `WIFI_LIST_RSP` (149): `ssid` repeated, the saved names, **most recently used first**
    (at most three), so the last one is the network a fourth `WIFI_SET` would replace. `UNSUPPORTED`
    without the `wifi` feature. The list already reflects every `WIFI_SET` the board answered `OK`.
    Passwords are never returned.
  - Feature bit `bonds` (14). Offer the phone screens only when it is set.
  - `BONDS_LIST` (22) / `BONDS_LIST_RSP` (150): `bond` repeated, struct `bond_entry` {`id` u32,
    `name` str 1-32 (absent = none set), `this_phone` bool (sent only when true)}. Order is board-defined.
    The `id` is non-zero and stable while the bond exists (also across reboots); it is **not** the phone's
    Bluetooth address and differs from board to board: do not show it as one.
  - `BOND_FORGET` (23) {`id`} / `BOND_FORGET_RSP` (151): `OK`, or `NOT_FOUND` for an unknown id. Forgetting
    the last bond opens pairing mode. When `id` is this phone's own bond the board sends `OK` first, then
    ends the link.
  - `BOND_SET_NAME` (27) {`name`, 0-32 bytes UTF-8, empty = remove} / `BOND_SET_NAME_RSP` (155): names the
    bond of the phone that sends it. Sending the name the board already has writes nothing, so sending it
    on every connection is fine. 33 bytes is `TOO_LARGE`.
  - Any of the three bond requests may answer `BUSY` (the board cannot read its bonds at that moment):
    try again later.
- **App work suggested:**
  - Requests in `lib/session/board_requests.dart`: `wifiList()`, `bondsList()`, `bondForget(id)`,
    `bondSetName(name)` (`wifiSave` / `wifiForget` exist already).
  - **Wi-Fi networks screen** (the one N-1 and N-2 deferred), when the `wifi` feature is set: the list from
    `WIFI_LIST`; add a network (SSID + password: empty = open, else 8-63 bytes); forget one or all; show
    `DEVICE_STATUS.wifi_ssid` / `wifi_state` for the join result (`auth_failed` = wrong password,
    `not_found` = out of range). With three saved, say that saving another replaces the last one listed.
  - **Paired phones screen**, when the `bonds` feature is set: the list from `BONDS_LIST`, this phone
    marked, others by name or "Phone N"; forget another phone after a confirmation. Forgetting this
    phone: confirm, expect the link to drop right after `OK`, then tell the user to remove the board in
    Android's Bluetooth settings too (the phone otherwise keeps reconnecting with keys the board no longer
    has), and stop auto-reconnect for that board.
  - **On every connection** (after Capabilities, when `bonds` is set): `BOND_SET_NAME` with the phone's
    device name (Android `Settings.Global.DEVICE_NAME`, falling back to the Bluetooth name or the model),
    cut to 32 UTF-8 bytes on a character boundary. Treat the name as personal data: do not log it.
  - Demo board and `test/support/memory_board.dart`: support the four requests. English and Vietnamese
    strings.
  - iPhones: until the iOS app exists they show as "Phone N"; the iOS app should send `BOND_SET_NAME` too.
- **Firmware fake board (for development):** it starts with one bond, the TCP client's (`this_phone`);
  console `bonded N` adds or removes simulated phones, `bonds` lists ids and names; `BOND_FORGET` of the
  client's bond closes the TCP connection after the response.
- **Bump:** `tools/bump_contract` to 0.19.0 once the firmware branch is merged. The Dart codec must pass
  the new `messages.json` cases (the four requests and responses, `BOND_SET_NAME` with 33 bytes or invalid
  UTF-8, `BOND_FORGET` without or with a short `id`); `wifi.json` and the new `bonds.json` are board-scope.
