# ePager app

Companion app for ePager boards (Paper e-paper, LCD): pairing, settings, per-app
notification filters, time sync, status, asset upload and firmware updates over Bluetooth LE. On
Android it also forwards phone notifications to the board; on iPhone the board reads them directly
through ANCS. Built with Flutter; Android first, iOS later.

The protocol is defined by the firmware repo's `contracts/` (sibling checkout `../epager-firmware`),
pinned in `contracts.lock`.

- Setup and commands: [docs/setup.md](docs/setup.md)
- Plan and decisions: [docs/PLAN.md](docs/PLAN.md)
- Milestones: [docs/MILESTONES.md](docs/MILESTONES.md); notes per milestone: [docs/milestone-notes/](docs/milestone-notes/)
- Rules for contributors and agents: [AGENTS.md](AGENTS.md)

## Android closed testing

Use the same Google account for all three steps.

1. Join the ePager Testers Google Group ([epager-testers@googlegroups.com](https://groups.google.com/g/epager-testers)).
2. [Opt in to the closed test on the web](https://play.google.com/apps/testing/one.tdpi.epager).
3. [Install ePager from Google Play](https://play.google.com/store/apps/details?id=one.tdpi.epager) on your Android phone.

## Run on a connected Android phone

Enable USB debugging on the phone, plug it in and accept the prompt. Use the SDK's `adb`
(`~/Android/Sdk/platform-tools/adb`), not `/usr/bin/adb`. In a non-interactive shell, run
`export PATH="$HOME/development/flutter/bin:$PATH"` first.

```bash
flutter devices                    # find the phone's device id
flutter run -d <device-id>         # build, install, run (debug; r = hot reload, R = restart, q = quit)
```

Build and install an APK without running it:

```bash
flutter build apk --debug
~/Android/Sdk/platform-tools/adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

The first build takes about 7 minutes (Gradle dependencies, NDK). To pair with a real board, allow
the Bluetooth (Nearby devices) permission when asked.

### Against the fake board over USB

```bash
tools/fake_board_run --view                                    # listens on 127.0.0.1:47800
~/Android/Sdk/platform-tools/adb reverse tcp:47800 tcp:47800   # phone's 127.0.0.1:47800 -> PC
```

In the app, choose the debug entry "Fake board (TCP)" and set the address to `127.0.0.1:47800`.
The default `10.0.2.2:47800` only works on the emulator. Details: [docs/setup.md](docs/setup.md).
