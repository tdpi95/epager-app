# Development setup

Android only for now; iOS waits for a Mac (milestone M8).

## Toolchain (as verified 2026-10-12 on Ubuntu 24.04)

| Tool | Version | Where |
|---|---|---|
| Flutter | stable 3.47.7 (Dart 3.13.5) | `~/development/flutter`, on PATH via `~/.bashrc` |
| Android SDK | platforms 36/36.1, build-tools 35-37, cmdline-tools 16111833 | `~/Android/Sdk` |
| JDK | 21.0.10, Android Studio's bundled JBR (`~/Apps/android-studio/jbr`, found by Flutter automatically) | AGP 9.1 / Gradle 9.3.1 from the Flutter template |
| git | system | needed by `tools/` and their tests |

Install Flutter the same way elsewhere:

```bash
git clone --depth 1 -b stable https://github.com/flutter/flutter.git ~/development/flutter
```

```bash
export PATH="$HOME/development/flutter/bin:$PATH" && flutter doctor
```

If `flutter doctor` reports missing Android cmdline-tools, install the "Command line tools only"
package from developer.android.com into `~/Android/Sdk/cmdline-tools/latest`, then run
`flutter config --android-sdk ~/Android/Sdk`. Two `adb` binaries exist on this machine
(`/usr/bin/adb` and the SDK's); prefer the SDK one.

## Repositories

```
epager/
  epager-app/        this repo
  epager-firmware/   firmware repo; contracts/ is the protocol source of truth (never edited from here)
```

Another firmware location: `export EPAGER_FIRMWARE_DIR=/path/to/epager-firmware`.

## Contract pin

`contracts.lock` pins the firmware commit and CONTRACT_VERSION.

```bash
tools/check_contracts
```

Exit 0 = OK; 1 = the firmware is at another commit, has local changes under `contracts/`, is missing,
or its CONTRACT_VERSION differs from the lock; 2 = lock missing or invalid. Locally it also warns when
the pinned commit is not on any remote branch (CI could not fetch it: push the firmware first).

After reviewing a contract change in the firmware repo:

```bash
tools/bump_contract
```

It shows the version change, the changed contract files and the CHANGELOG diff, asks for confirmation
(`--yes` to skip), and rewrites the lock. It accepts a ref (`tools/bump_contract v0.7.0`), and never
changes the firmware checkout.

## Fake board (integration tests and manual testing)

The integration tests (`test/integration/`) start the firmware's fake board themselves, one process
per test on a free port. They need the firmware's Python tools venv, and cmake + ninja (from PATH or
`~/.espressif`) for the first build of the core library:

```bash
python3 -m venv ../epager-firmware/tools/.venv && ../epager-firmware/tools/.venv/bin/pip install -r ../epager-firmware/tools/requirements.txt
```

```bash
flutter test test/integration
```

`flutter test` runs them too (tag `integration`; `flutter test -x integration` skips them).

To use the app against the fake board by hand (debug builds show a "Fake board (TCP)" entry):

```bash
tools/fake_board_run
```

The Android emulator reaches it at `10.0.2.2:47800` (the default address). A phone over USB:
`adb reverse tcp:47800 tcp:47800`, then set the address to `127.0.0.1:47800`. `tools/fake_board_run
--view` adds the simulated screen; type `help` in its console for the simulation commands.

## Everyday commands

```bash
flutter test
```

```bash
flutter analyze && dart format --output=none --set-exit-if-changed .
```

```bash
flutter build apk --debug
```

## Release signing (Google Play)

Release builds are signed with the **upload key** from `android/key.properties`. Without that file
they fall back to the debug key, which Play rejects. Play App Signing holds the app signing key; a
lost upload key can be reset in Play Console (slow), so back up the keystore and its passwords.

1. Create the keystore outside the repo:

   ```bash
   keytool -genkey -v -keystore ~/keys/epager-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Create `android/key.properties` (gitignored, never commit it):

   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=/home/<you>/keys/epager-upload.jks
   ```

   A relative `storeFile` resolves against `android/app/`.
3. Bump the build number after `+` in `pubspec.yaml` `version:` for every upload, then:

   ```bash
   flutter build appbundle --release
   ```

   Upload `build/app/outputs/bundle/release/app-release.aab`. Check the signer with
   `keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab`.

## CI (GitHub Actions)

`.github/workflows/ci.yml` checks out this repo as `epager-app` and the firmware at the pinned commit
as `epager-firmware` (same sibling layout), then runs `check_contracts`, format, analyze, tests and a
debug APK build with Flutter 3.47.7 and JDK 21. Before the tests it creates the firmware tools venv
and builds only the fake board's core library (`-DEPAGER_WITH_UI=OFF`: no LVGL download).

The firmware repo is private, so CI needs a **read-only deploy key**:
1. `ssh-keygen -t ed25519 -N '' -C epager-app-ci -f epager_app_ci`
2. Firmware repo → Settings → Deploy keys → add `epager_app_ci.pub`, read-only.
3. App repo → Settings → Secrets and variables → Actions → secret `FIRMWARE_DEPLOY_KEY` = contents of
   `epager_app_ci`; then delete the local key files.

The pinned firmware commit must be pushed before CI can check it out.
