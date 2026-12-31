# DJ Light Engine

An open-source macOS app that listens to DJ software (Rekordbox) on your Mac, analyzes the music locally, and turns a single addressable LED strip into genre-aware lighting through an ESP32 running WLED.

**Version 2.0.0 · GENRE LIGHTING** · macOS 14+ · Apple Silicon · MIT License

[中文版 README](README_CN.md)

> **Verification status, in one line:** unit tests (77), simulated pipeline runs and offscreen UI snapshots pass; the 2.0 renderer and DDP output have **not** been tested against a physical LED strip, a real WLED controller, or live Rekordbox audio by the maintainers. Details are in [docs/TESTING.md](docs/TESTING.md).

![Setup Wizard](docs/screenshots/setupWizard.png)

## What it does

- **Listens to Rekordbox, automatically.** It detects Rekordbox starting and quitting, captures only that app's audio with ScreenCaptureKit (or an optional loopback input such as BlackHole), and reconnects by itself if the stream drops.
- **Analyzes music on-device.** FFT spectrum bands, RMS/peak, spectral flux, tempo and beat phase tracking, and section detection (Ambient, Groove, Build, Drop, Break, Transition) using Apple's Accelerate framework. No cloud calls, no telemetry.
- **Drives a strip with one pixel renderer.** Eight profiles — Tech House, Reggaeton, Hip-Hop, Afrobeats, Amapiano, R&B, EDM/Pop, and a Custom profile — share a four-state machine (IDLE / GROOVE / BUILD·BREAK / DROP·IMPACT) and one renderer. Each profile defines its own palette, motion, pulses, chases, tail length and impact style.
- **Talks DDP to WLED.** Frames go over UDP port 4048; the strip length is configurable (not hard-coded to 180), and the sender skips frames when Wi-Fi send latency spikes.
- **Keeps power and eyes in check.** Master brightness is capped at 92%, an estimated PSU current budget scales frames when needed, impacts have cooldowns, R&B and Amapiano never flash, and a dedicated blackout button is always one click away.
- **Guides first-time setup.** A 12-step wizard checks macOS, explains the audio permission, finds or accepts a WLED IP, tests the connection, picks the strip type, sets pixel count, colour order, brightness, runs a test pattern and an audio check.

![Dashboard](docs/screenshots/dashboard.png)

## Screens

The in-app interface is currently in Simplified Chinese.

| Page | What it shows |
| --- | --- |
| Setup Wizard | 12-step first-run checklist (also reachable from Settings) |
| Dashboard | Current profile and state, strip actions, Tech House classic scenes |
| Genre Studio | 8 profile cards with live 48-pixel previews, Auto Lighting, Custom profile editor |
| Scenes | RED 1.0 manual scenes and palette editing |
| Analysis | Live spectrum, BPM, beat phase, section, manual BPM lock |
| WLED Device | Controller address, connection test, strip settings, power budget |
| Diagnostics | A–G compatibility scenarios and environment report export |
| Settings | Capture mode, bundle ID, FPS, launch at login, re-run wizard |

More screenshots: [Genre Studio](docs/screenshots/genreStudio.png) · [WLED Device](docs/screenshots/device.png) · [Settings](docs/screenshots/settings.png) · [Analysis](docs/screenshots/analysis.png) · [Scenes](docs/screenshots/scenes.png) · [Diagnostics](docs/screenshots/diagnostics.png)

## Installation

### Download a release

Grab the latest DMG or ZIP from the [Releases](https://github.com/dennis66598/Dennis-DJ-APP/releases) page and verify it:

```bash
shasum -a 256 -c SHA256SUMS.txt
```

Open the DMG, drag **DJ Light Engine** to Applications, then launch it.

**The release is ad-hoc signed, not notarized.** On first launch macOS may block it. Right-click the app in Finder, choose **Open**, and confirm. Do not disable Gatekeeper system-wide. Because the signature is not tied to a Developer ID, macOS may ask for the Screen & System Audio Recording permission again after each rebuild or new release.

### Build from source

Requires macOS 14+, and Xcode 16+ or the Command Line Tools with Swift 6.

```bash
git clone https://github.com/dennis66598/Dennis-DJ-APP.git
cd Dennis-DJ-APP
make setup    # checks tools, installs nothing
make test     # 77 tests, 8 suites
make app      # builds build/DJ Light Engine.app
make install  # copies to /Applications (or ~/Applications)
```

Other targets: `make build`, `make snapshots`, `make soak`, `make probe WAV="..."`, `make package` (ZIP + DMG + checksums), `make clean`, `make clean-all`.

Full details: [docs/INSTALLATION.md](docs/INSTALLATION.md).

## Quick start

1. Launch the app. On a fresh config, the **Setup Wizard** opens first.
2. Work through the 12 steps; steps without hardware (WLED discovery, connection, strip test, audio test) can be skipped and revisited later.
3. Start Rekordbox and play music. The strip follows.

Step-by-step reference: [docs/QUICK_START.md](docs/QUICK_START.md). Hardware, WLED and Rekordbox setup have their own guides:

- [docs/HARDWARE_SETUP.md](docs/HARDWARE_SETUP.md) — strip presets, wiring checklist, power budget
- [docs/WLED_SETUP.md](docs/WLED_SETUP.md) — WLED configuration and DDP
- [docs/REKORDBOX_SETUP.md](docs/REKORDBOX_SETUP.md) — permissions, capture states, loopback option
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
- [docs/SAFETY.md](docs/SAFETY.md) — read before connecting a strip

![Genre Studio](docs/screenshots/genreStudio.png)

## Hardware and requirements

- macOS 14 Sonoma or later; prebuilt releases are **arm64 (Apple Silicon) only**.
- An ESP32 or ESP8266 board running **WLED** (0.13 or later recommended) on the same local network.
- An addressable LED strip: WS2815 (12 V) is the reference target; WS2812B, WS2811 and SK6812 (5 V) are selectable presets. The reference build was designed around 3 m of WS2815 at 60 LEDs/m = 180 pixels.
- Rekordbox 6/7 for audio capture (default bundle ID `com.pioneerdj.rekordboxdj`, editable in Settings). Loopback mode is optional and requires a virtual audio device you install yourself (e.g. BlackHole).

The app does not include, install or modify WLED firmware, Rekordbox, or audio drivers.

## Privacy

- No telemetry, no analytics, no accounts, no network calls other than your local WLED controller and local mDNS discovery.
- Audio is processed in memory on the Mac and never written or uploaded.
- Configuration, logs and reports live only in `~/Library/Application Support/DJLightEngine/`. Set `DJLE_CONFIG_DIR` to keep them somewhere else.
- The repository contains only source code, tests, docs and UI snapshots rendered by the app itself. It contains no config files, logs, personal track data or real hardware identifiers.

See [SECURITY.md](SECURITY.md).

## Testing and what is not verified

| Layer | Status |
| --- | --- |
| Unit tests — 77 tests / 8 suites (config compatibility, DSP, beat tracking, sections, power & DDP, 20 genre tests, 9 setup-wizard tests) | **Pass** locally (macOS 27.2.1 arm64, Swift 6.4.2) |
| Offscreen UI snapshots of wizard + 7 pages | **Pass** locally |
| Simulated long-running soak (`DJLightEngineSoak`, synthetic audio, 180→240→300 px) | Runs without hardware; see [docs/TESTING.md](docs/TESTING.md) for the recorded 30-minute engineering run |
| Offline WAV probe (`DJLightEngineMusicProbe`) | Tool included; earlier run used 2 demo tracks × 8 profiles, not a per-genre library |
| Physical ESP32 + WLED + WS2815 strip over DDP | **Not verified** |
| Live Rekordbox capture end-to-end with the 2.0 build | **Not verified** |
| Developer ID signing and notarization | **Not done** (ad-hoc signed only) |

CI (GitHub Actions, `macos-15` runner) runs the build, the unit tests, the app bundle assembly and a snapshot smoke test on every push. Simulated tests are never presented as hardware results; see [docs/TESTING.md](docs/TESTING.md) for the full breakdown and [CHANGELOG.md](CHANGELOG.md) for the 2.0.0 changes.

## Project structure

```
Dennis-DJ-APP/
├─ Package.swift              SwiftPM manifest (no third-party dependencies)
├─ Sources/
│  ├─ DJLightEngineCore/      analysis, profiles, renderer, power limiter, DDP, config, wizard rules
│  ├─ DJLightEngineApp/       macOS app: AppModel, Services (capture, WLED, DDP), Views
│  ├─ DJLightEngineSoak/      CLI: simulated soak test
│  └─ DJLightEngineMusicProbe/CLI: offline WAV probe
├─ Tests/DJLightEngineCoreTests/  77 Swift Testing tests
├─ scripts/                   bootstrap, build, install, clean, run_tests, package_dmg
├─ docs/                      installation, quick start, hardware, WLED, Rekordbox, troubleshooting,
│                             safety, architecture, testing + screenshots/
├─ .github/                   CI, release workflow, issue templates, PR template
├─ Makefile  LICENSE  CHANGELOG.md  CONTRIBUTING.md  SECURITY.md  CODE_OF_CONDUCT.md  THIRD_PARTY_NOTICES.md
└─ README.md  README_CN.md
```

Architecture overview: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## License

[MIT](LICENSE) © 2026 dennis66598 and DJ Light Engine contributors.

Why MIT rather than Apache-2.0:

| | MIT | Apache-2.0 |
| --- | --- | --- |
| Permissions | Use, modify, redistribute, sublicense, sell | Same |
| Notice required | Keep the copyright and license text | Keep license, NOTICE if present, and state changes made |
| Patent grant | Not explicit | Explicit patent license from contributors |
| Trademark | Not addressed | Explicitly does not grant trademark rights |
| Length and fit | Very short and permissive | Longer, includes contribution and termination terms |

MIT was chosen to keep the project simple to reuse, including copying small pieces into other apps. It gives no express patent grant and no express trademark rule; the project name and logo are not licensed for use as a mark. If your organization needs an explicit patent grant or a contributor license agreement flow, Apache-2.0 is the usual alternative; a fork may relicense under Apache-2.0 as long as it keeps the original MIT notice.

Third-party components: none bundled. Apple frameworks are used under the macOS SDK; WLED, Rekordbox and BlackHole are separate software. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Limitations and known gaps

- **No real hardware validation yet** (see table above). Treat first device bring-up as experimental.
- **Interface language** is Simplified Chinese only in this release.
- **Track library coverage**: the offline probe was run on two demo tracks, not two representative tracks per genre.
- **No track prediction**: section detection reacts to audio that has already played; it does not read Rekordbox waveforms or cue points.
- **RGBW strips** are driven as 3-channel RGB; the white channel is not used.
- **No DMX, moving heads, lasers or multi-zone fixtures** — the project targets one addressable strip on WLED.
- **Intel Macs** are not supported by prebuilt binaries and untested from source.
- **No notarized download**; first launch needs the right-click → Open step.

## Contributing

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) first. Never include real IP addresses, Wi-Fi names, tokens, config files or logs in a commit or issue.
