# Testing and Verification Status

This page separates what is covered by automated tests from what has only been simulated and what has **not** been verified. Please keep this distinction when reporting results or opening issues.

## Summary

| Layer | Scope | Status |
| --- | --- | --- |
| Unit tests (Swift Testing) | 77 tests in 8 suites: config compatibility, DSP, beat tracking, sections/scenes, power & DDP, 20 genre tests, 9 setup-wizard tests | Pass on macOS 27.2.1 arm64, Swift 6.4.2 (Command Line Tools) |
| Offscreen UI snapshots | `--snapshot` renders the wizard and all 7 app pages to PNG with an isolated config dir | Pass locally |
| Short simulated soak | `DJLightEngineSoak` with synthetic audio, 8 profiles rotating, 180→240→300 px resize, DDP packet validation | Runs without hardware; see below |
| Offline real-track probe | `DJLightEngineMusicProbe` decodes local WAV files, runs the same core pipeline, reports per-profile stats | Tool available; not run by CI (no licensed music in the repo) |
| Real WLED controller + WS2815 strip over DDP | Physical hardware | **Not verified** by the maintainers |
| Live Rekordbox audio capture end-to-end (2.0 build) | ScreenCaptureKit + Rekordbox | **Not verified** by the maintainers |
| Signed/notarized distribution | Developer ID + notarization | Not done: ad-hoc signed only |

## Automated unit tests

```bash
make test
# ✔ Test run with 77 tests in 8 suites passed
```

| Suite | Tests | What it covers |
| --- | --- | --- |
| `AppConfigCompatibilityTests` | 7 | Config defaults, old-config migration, typed decoding |
| `BeatTrackerTests` | 5 | BPM estimation, phase, locking behavior on synthetic signals |
| `DSPTests` | 5 | FFT bands, RMS, silence, spectral features |
| `GenreTests` | 20 | 8 profiles defined with exact palette values, motion parameters differ across profiles, same-input outputs differ, warm/purple color constraints, state machine transitions, impact cooldown, custom profile persistence, 180/240/300 px rendering |
| `PowerAndDDPTests` | 7 | Power limiter scaling, DDP header/length/chunking |
| `RedSceneTests` | 19 | RED 1.0 scenes and palette |
| `SectionAndSceneTests` | 5 | Section detector and scene engine |
| `SetupWizardTests` | 9 | 12-step order, host normalization/validation, default preset (WS2815 12 V 60/m 3 m = 180 px), chipset application, clamping (pixels, brightness), step advance/skip/back/reset, finalize, config round-trip, old config missing fields, corrupt enum and wrong-type fallback, sanitized bounds |

New in the open-source release: the setup wizard data layer, config fields (`firstRunCompleted`, `ledChipset`, `ledColorMode`, `ledColorOrder`), stricter sanitization and tolerant decoding are covered by `SetupWizardTests`. The wizard **UI** (`SetupWizardView`) is verified only by an offscreen snapshot, not by an interactive UI test suite.

## Offscreen snapshots

```bash
DJLE_CONFIG_DIR="$(mktemp -d)/Library/Application Support/DJLightEngine" \
  .build/release/DJLightEngine --snapshot docs/screenshots-test
```

Produces `setupWizard.png` plus `dashboard.png`, `genreStudio.png`, `scenes.png`, `analysis.png`, `device.png`, `diagnostics.png`, `settings.png`. With a clean config directory the wizard is the first screen, which confirms the `firstRunCompleted` gate without touching the real `~/Library/Application Support/DJLightEngine` directory.

## Simulated soak (no hardware)

`DJLightEngineSoak` feeds synthetic structured audio through the real core pipeline (analysis → beat → section → GenreEngine) on a timer, rotating all profiles every 60 s and resizing the strip 180 → 240 → 300 px, while encoding DDP packets and validating them. It does not open a network socket to a controller and does not represent real light output.

A 30-minute soak run on the pre-open-source 2.0 build reported (engineering record, not re-run by CI):

- ~54,900 frames over 30 minutes, average ~29.9999 FPS at the 30 FPS target
- 0 malformed DDP packets, 0 out-of-range pixels
- max pixel value 0.850 (within the 0.92 ceiling after soft clip)
- peak RSS ~30.7 MB
- runtime reconfiguration 180 → 240 → 300 px without restart

Run it yourself:

```bash
make soak                        # 60-second smoke run
.build/release/DJLightEngineSoak --seconds 1830 --out soak_report.json
```

## Offline real-track probe

`DJLightEngineMusicProbe` reads WAV files (PCM 16/32-bit, Float32, 8-bit), pushes them through the same core analysis and genre pipeline, and writes per-profile statistics to JSON. Earlier development ran it on two demo tracks across all 8 profiles; the audio files are not redistributable, so they are not in this repository and CI does not run the probe.

```bash
make probe WAV="/path/track1.wav /path/track2.wav"
```

Limitation: only two demo tracks were available during development, not the "two representative songs per genre" that would be ideal. Treat per-genre musical fit as unvalidated on a broad library.

## What is NOT verified

- **No physical LED hardware has been connected.** The 2.0 renderer, DDP output path, auto frame skipping, WLED connection test, strip test pattern and the wizard's hardware steps have never been exercised against a real ESP32 + WLED controller and WS2815 strip by the maintainers. Behavior with real hardware is unknown.
- **Network failure recovery** (Wi-Fi drop, controller reboot, IP change) is implemented in code but not tested on a real network.
- **Live Rekordbox capture** end-to-end with the 2.0 build: the ScreenCaptureKit code path was exercised during 1.0 development, but permissions and capture were not re-run against this build. The A–G compatibility scenarios are provided for users to run on their own setup.
- **Long-duration real-world stability** at 45/60 FPS on physical hardware.
- **Intel Macs**: prebuilt releases are arm64 only; source builds on Intel are untested.
- **macOS 14/15**: tested on macOS 27.2.1 only. APIs used are available since macOS 14, but this is not the same as testing on 14.

## Reporting your hardware results

If you run this on real hardware, a short issue with your controller board, WLED version, strip model, macOS version and what worked or did not would help move items from "not verified" to "verified". See the bug report template.
