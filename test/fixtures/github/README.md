Recorded 2026-12-06 from the public `tdpi95/epager-firmware` repository, no token:

- `manifest_v0.4.0.json`: `https://github.com/tdpi95/epager-firmware/releases/latest/download/manifest.json`, as served.
- `releases_api.json`: `https://api.github.com/repos/tdpi95/epager-firmware/releases?per_page=10`, trimmed to
  the fields the app reads (`tag_name`, `prerelease`, `draft`, assets' `name`, `size`, `browser_download_url`)
  plus `name` and `published_at`.

Tests serve them through `package:http/testing.dart` (no network in tests).
