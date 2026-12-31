# Contributing

Thanks for taking the time to improve DJ Light Engine. This document covers the development setup, coding expectations, and the rules that keep the repository free of personal data.

## Development setup

Requirements: macOS 14 or later, and either Xcode 16+ or the Command Line Tools (`xcode-select --install`) with Swift 6.

```bash
make setup   # checks the machine; does not install anything
make build   # debug/release build via SwiftPM
make test    # Swift Testing suite
make app     # builds build/DJ Light Engine.app (ad-hoc signed)
```

The project is a single SwiftPM package. `DJLightEngineCore` holds pure logic (analysis, profiles, renderer, DDP encoding, config). `DJLightEngineApp` holds the macOS app and system services. `DJLightEngineSoak` and `DJLightEngineMusicProbe` are command-line tools used for simulation and offline checks.

## Where to start

- Read `docs/ARCHITECTURE.md` first; it describes the data flow from audio capture to DDP packets.
- `docs/TESTING.md` lists what is covered by automated tests and what still requires real hardware. Please keep that distinction intact in PRs and docs.
- Issues labelled `good first issue` are a reasonable entry point.

## Coding guidelines

- Keep the core target free of AppKit/SwiftUI imports; it must stay unit-testable without a window server.
- The UI intentionally avoids SwiftUI property-wrapper macros that depend on the full Xcode macro plugin; app state lives in `AppModel` (`@Published`), and bindings come from `model.cfg(...)`. Follow the existing pattern.
- New configuration fields must:
  1. Have a default value.
  2. Decode tolerantly: missing, mistyped or unknown values fall back to defaults and never invalidate the whole config.
  3. Be clamped in `sanitized()`.
  4. Have a round-trip and migration test in `Tests/DJLightEngineCoreTests/`.
- Do not hard-code pixel counts. The strip length is user-configurable (1...2048 in config; the UI presets are 180 / 240 / 300).
- Keep source comments readable to a contributor who does not know the original author; do not add personal names, hostnames, IP addresses or local paths.

## Tests

```bash
make test
```

Tests use Swift Testing (`@Test`, `#expect`). Note that `#expect` cannot call `mutating` methods directly; assign the result to a local variable first (see existing tests for the pattern).

When a change affects the renderer or output path, describe in the PR what was verified by unit tests, what by simulation (`DJLightEngineSoak`), and what (if anything) on real hardware.

## Privacy rules for commits

Never commit:

- `config.json`, `scenario_results.json`, logs, soak/probe output, diagnostic reports
- real IP addresses, Wi-Fi SSIDs, WLED device names, tokens, keys or certificates
- screenshots containing personal data, other desktop apps, or local paths with your username

`--snapshot` renders the app's own UI only; prefer those over full-screen screenshots.

## Pull requests

- Keep PRs focused. One topic per PR.
- Fill in the PR template, including the test plan and whether hardware testing was performed.
- By contributing, you agree that your contributions are licensed under the MIT License (see `LICENSE`).

## Reporting bugs and security issues

- Bugs and feature requests: open an issue using the templates.
- Security problems: follow `SECURITY.md`; do not open a public issue.
