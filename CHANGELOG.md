# Changelog

All notable changes to DJ Light Engine are documented here. The format loosely follows Keep a Changelog, and versions follow Semantic Versioning.

## [2.0.0] - 2026-12-31

First public open-source release.

### Added
- **First-run Setup Wizard** (12 steps): macOS check, Screen & System Audio Recording permission, WLED discovery, manual IP entry, connection test, LED strip model, pixel count, RGB/RGBW and color order, max brightness, strip test pattern, audio input test, finish. The wizard is the first screen on a clean install and can be re-run from Settings.
- LED strip options in config: `ledChipset`, `ledColorMode`, `ledColorOrder` with built-in presets for WS2815 12V, WS2815 96 LEDs/m, WS2812B 5V and SK6812 5V.
- `DJLE_CONFIG_DIR` environment variable to isolate config/logs/reports in another directory (used for clean-room testing).
- `--snapshot <dir>` offscreen UI renderer, including `setupWizard.png`.
- Open-source project files: README (English / Chinese), docs, scripts, Makefile, GitHub Actions CI and release workflows, issue templates.

### Changed
- `AppConfig` sanitization now clamps pixel count to 1...2048 (bounded by `maxSupportedLEDs`), LEDs per meter 1...200, PSU ratings, and master brightness 0.05...0.92.
- Generic defaults and placeholder text replace machine- or person-specific names.
- Config decoding tolerates missing or mistyped new fields and falls back to defaults.

### Existing in 2.0.0 (GENRE LIGHTING)
- 8 genre profiles (Tech House, Reggaeton, Hip-Hop, Afrobeats, Amapiano, R&B, EDM/Pop, Custom) with a shared four-state machine (IDLE / GROOVE / BUILD-BREAK / DROP-IMPACT) and a single pixel renderer.
- Local audio analysis (FFT, beat tracking, section detection) with no cloud calls.
- Rekordbox detection and ScreenCaptureKit app-level audio capture, plus optional loopback input.
- WLED / DDP (UDP 4048) output with adaptive frame pacing and power limiting.
- Diagnostics page with A-G compatibility scenarios and Markdown report export.

### Known limitations
- Nothing in the 2.0.0 renderer or output path has been validated against a physical WS2815 strip, an ESP32 running WLED, or live Rekordbox audio in an end-to-end session. See [docs/TESTING.md](docs/TESTING.md).
- Release builds are ad-hoc signed and not notarized.
