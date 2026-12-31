# Installation

DJ Light Engine runs on macOS 14 (Sonoma) or later. Release builds are compiled for Apple Silicon (arm64).

There are three ways to install it:

1. [Prebuilt release](#option-1-prebuilt-release-dmgzip) (DMG or ZIP from GitHub Releases)
2. [Build from source](#option-2-build-from-source) (recommended if you want to inspect or modify the code)
3. [Run the SwiftPM binary directly](#option-3-run-from-swiftpm)

## Option 1: Prebuilt release (DMG/ZIP)

Download from the repository's Releases page:

- `DJ-Light-Engine-v2.0.0-macOS-arm64.dmg`
- `DJ-Light-Engine-v2.0.0-macOS-arm64.zip`
- `SHA256SUMS.txt`

Verify the download before opening it:

```bash
shasum -a 256 -c SHA256SUMS.txt
```

Open the DMG, drag **DJ Light Engine** into **Applications**, and launch it.

### About macOS Gatekeeper and signing

Release builds are **ad-hoc signed only**. They are not signed with an Apple Developer ID and are not notarized. On first launch macOS may say the app "cannot be opened because the developer cannot be verified" or that it is damaged.

What to do:

1. Open **Finder → Applications**.
2. **Right-click** (or Control-click) **DJ Light Engine** and choose **Open**.
3. Confirm **Open** in the dialog. macOS remembers the choice for that copy of the app.

If macOS still refuses to launch it, check that the download was not modified (verify the checksum) and that you moved the app to Applications. **Do not disable Gatekeeper system-wide** (`spctl --master-disable`); it weakens protection for every app on your Mac.

Because the app is ad-hoc signed, the Screen & System Audio Recording permission is tied to the exact build. After you rebuild the app yourself, or install a new release, macOS may ask for permission again. See [REKORDBOX_SETUP.md](REKORDBOX_SETUP.md#permissions).

## Option 2: Build from source

Requirements:

- macOS 14 or later
- Xcode 16 or later, **or** the Command Line Tools: `xcode-select --install`
- Swift 6 toolchain (bundled with Xcode 16 / recent Command Line Tools)

```bash
git clone https://github.com/dennis66598/Dennis-DJ-APP.git
cd Dennis-DJ-APP
make setup     # checks macOS / Swift / tools; installs nothing
make test      # 77 tests, 8 suites
make app       # builds build/DJ Light Engine.app
make install   # copies the app to /Applications (or ~/Applications)
```

If you use only the Command Line Tools (no full Xcode), `swift test` may report a missing `TestingMacros` plugin. `make test` calls `scripts/run_tests.sh`, which adds the plugin path under `/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing` when it exists.

To build a distributable ZIP and DMG locally:

```bash
make package   # writes dist/*.zip, dist/*.dmg, dist/SHA256SUMS.txt
```

## Option 3: Run from SwiftPM

```bash
swift run -c release DJLightEngine
```

This starts the raw executable (no `.app` bundle). Menu bar integration, launch-at-login and the microphone usage description in `Info.plist` only work properly in the bundled app from `make app`.

## Clean-room check

`DJLE_CONFIG_DIR` points the app at a different configuration directory. It is useful to test a fresh install without touching your real settings:

```bash
DJLE_CONFIG_DIR="$HOME/tmp/djle-test" open -a "DJ Light Engine" --env DJLE_CONFIG_DIR="$HOME/tmp/djle-test"
```

On a clean directory the first-run Setup Wizard appears. Your normal config at `~/Library/Application Support/DJLightEngine/` is not read or written.

## First launch

On a fresh install the app opens the **12-step Setup Wizard**. See [QUICK_START.md](QUICK_START.md). You can skip the hardware and audio steps and complete them later; the wizard can be re-run from **Settings → Re-run Setup Wizard**.

## Uninstall

1. Quit the app.
2. Delete `~/Library/Application Support/DJLightEngine/` (config, logs, reports).
3. Delete `/Applications/DJ Light Engine.app` (or `~/Applications/...`).
4. If you want to remove the granted permission record: `tccutil reset ScreenCapture com.djlightengine.app`.
