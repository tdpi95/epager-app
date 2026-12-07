# Store listing and declarations

The public pages live in `site/` and are published to GitHub Pages by `.github/workflows/pages.yml`.
They are the source for the store forms: change the site first, then the consoles. Console wording
changes often: check it at submission.

| Page | Use for |
|------|---------|
| `site/privacy.html` | Play: Privacy policy URL. App Store: Privacy Policy URL |
| `site/support.html` | App Store: Support URL (required). Play: website / contact |
| `site/declarations.html` | Data safety and App Privacy answers, permission reasons, FGS text |
| `site/index.html` | Play: website. App Store: Marketing URL |

Base URL once published: `https://tdpi95.github.io/epager-app/` (if served from this repo).

## Before adding crash reporting (or any SDK that sends data)

The site and both store forms say "no data collected, no crash reporting". Crash reports leave the
phone and reach the developer or a provider, so they are collection. In the same release:

- Privacy policy (`site/privacy.html`): name the provider, what a report holds (stack trace, device
  model, OS and app version, any install ID), retention, opt-in/out, and that reports never contain
  notification content or app ids (redacting logger, AGENTS.md). Update the effective date, and
  publish before the release reaches users. Remove "no crash reporting" from `index.html`,
  `declarations.html` §1 and `support.html`.
- Play Data safety: "App info and performance → Crash logs" (and "Diagnostics" if sent), plus
  "Device or other IDs" if the SDK sets an install ID; collected, shared with the provider only if it
  is not a service provider, encrypted in transit, optional if the user can turn it off. Answer the
  deletion question.
- App Store: label "Data Linked/Not Linked to You → Diagnostics → Crash Data", purpose App
  Functionality; add the SDK's data types to `PrivacyInfo.xcprivacy` and check its own manifest.
- Prefer opt-in, and a provider that does not need an INTERNET use beyond the documented one.

## Google Play Console

- **Data safety**: collects no data, shares no data (`site/declarations.html` §2). Judgment call to
  re-check at submission: Google defines "collect" as transmitting data off the device. Notification
  content and the phone's name leave the phone, but only to the user's own board over the encrypted
  BLE bond, which Google's end-to-end-encryption exception covers (unreadable by anyone but sender and
  recipient, the developer included). If Google disagrees, declare "Messages → Other in-app messages"
  and "Personal info → Other info" (the phone's name) as collected, not shared, encrypted in transit, required for forwarding.
- **App access** for Play reviewers requires no account or hardware. On the Boards screen, scroll
  to **Try without a board** and select **Demo board: Paper** or **Demo board: LCD**.
- **Foreground service** (`connectedDevice`) guidance is in the
  [background connection declaration](../site/declarations.html#fgs).
- **Notification access and prominent disclosure** still need review before submission. Keep the
  [notification access declaration](../site/declarations.html#notification-access) in sync with
  `forwardingNotificationAccessBody` and `forwardingPrivacy`.
- **Ads**: no. **Target audience**: 13+ (not children). **Account deletion**: not applicable (no
  accounts). **Government / financial / health / news**: no.
- **Content rating (IARC)**: utility, no user content, no sharing of location or personal data.

## App Store Connect (M8)

- **App Privacy**: Data Not Collected; no tracking.
- **Privacy manifest** (`ios/Runner/PrivacyInfo.xcprivacy`): `NSPrivacyTracking` false, no collected
  data types, required-reason API `NSPrivacyAccessedAPICategoryUserDefaults` with `CA92.1`
  (`shared_preferences`). `TODO(verify)`: plugins' own manifests and any other required-reason APIs
  at M8.
- **Info.plist**: `NSBluetoothAlwaysUsageDescription`, for example "ePager uses Bluetooth to connect to
  your ePager board." `ITSAppUsesNonExemptEncryption` = `NO` (HTTPS and OS Bluetooth pairing only).
- **Age rating**: 4+. **Sign-in for review**: none; demo board.
- The iOS app never claims to send notifications (AGENTS.md); the listing must say iOS shares them
  with the board directly.
