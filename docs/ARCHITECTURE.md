# Architecture

DJ Light Engine is a single SwiftPM package with a small, layered structure:

```
Sources/
├─ DJLightEngineCore/        # pure logic, no AppKit/SwiftUI, fully unit-testable
│  ├─ Models.swift           # AppConfig, AudioFeatures, BeatState, SectionState, ...
│  ├─ FirstRunSetup.swift    # LED chipset presets, 12 wizard steps, wizard rules & state
│  ├─ SpectrumAnalyzer.swift # FFT bands, RMS, flux, spectrum
│  ├─ BeatTracker.swift      # BPM, beat phase, bar phase, confidence
│  ├─ SectionDetector.swift  # Ambient / Groove / Build / Drop / Break / Transition
│  ├─ GenreProfiles.swift    # 8 genre profiles (palettes + ~45 motion parameters)
│  ├─ GenreEngine.swift      # four-state machine + unified pixel renderer
│  ├─ RedSceneEngine.swift   # original RED 1.0 engine, used by the Tech House profile
│  ├─ LightingSceneEngine.swift
│  ├─ RedPalette.swift       # palette definitions and custom hex overrides
│  ├─ PowerLimiter.swift     # PSU budget math and frame scaling
│  ├─ DDPProtocol.swift      # DDP packet encoding
│  └─ SynthSignals.swift     # synthetic test signals for soak/tests
├─ DJLightEngineApp/         # macOS app (AppKit + SwiftUI)
│  ├─ DJLightEngineApp.swift # entry point, AppDelegate, --snapshot renderer
│  ├─ AppModel.swift         # single observable state object (Combine @Published)
│  ├─ AnalysisPipeline.swift # audio frames -> features -> beat -> section -> render
│  ├─ Services/              # capture, WLED HTTP/discovery, DDP transport, diagnostics
│  └─ Views/                 # Dashboard, Genre Studio, Scenes, Analysis, Device, Diagnostics, Settings, SetupWizard
├─ DJLightEngineSoak/        # CLI: synthetic long-running pipeline soak (no hardware)
└─ DJLightEngineMusicProbe/  # CLI: offline WAV -> core pipeline -> per-profile stats
Tests/DJLightEngineCoreTests/ # Swift Testing: 77 tests in 8 suites
```

## Data flow

```
Rekordbox (or loopback device)
        │  ScreenCaptureKit app-level audio / AVAudioEngine
        ▼
ScreenCaptureService / LoopbackCaptureService   (DJLightEngineApp/Services)
        │  48 kHz Float32 mono PCM buffers
        ▼
AnalysisPipeline                                (DJLightEngineApp)
        ├─ SpectrumAnalyzer  → AudioFeatures (bands, RMS, flux, transient, silence)
        ├─ BeatTracker       → BeatState (BPM, phase, bar phase, lock)
        └─ SectionDetector   → SectionState (section, intensity, build progress)
        ▼
GenreEngine                                     (DJLightEngineCore)
        ├─ four-state machine: IDLE / GROOVE / BUILD·BREAK / DROP·IMPACT
        └─ GenreFieldRenderer.render(...) → [RGB] at ledCount pixels
        ▼
PowerLimiter  → master brightness cap + PSU current scaling
        ▼
DDPProtocol.encode(...)  → UDP packets to wledHost:4048
        ▼
ESP32 + WLED → WS2815 strip
```

The render timer runs on a dedicated high-priority queue at the configured FPS (30/45/60, default 30). Audio callbacks arrive on their own serial queue and hand frames to the pipeline; the UI reads published state on the main thread.

## Core design decisions

**One renderer, many profiles.** All eight profiles go through `GenreFieldRenderer`. A profile is a palette plus a `GenreMotion` parameter set (flow speed, tail length, pulse pattern, chase count/span, impact style, cooldowns...). Custom profiles reuse one of the seven built-in motion templates and override color, speed, brightness, sensitivity and transition time. This keeps output consistent and makes profiles testable without a UI.

**One state machine.** `GenreEngine.updateState` is shared by every profile. Thresholds, hysteresis, dwell times and cooldowns are parameters; profiles such as R&B and Amapiano disable flashing impacts. The Tech House profile keeps a compatibility path to the original `RedSceneEngine`.

**No cloud, no third-party packages.** Analysis uses Accelerate/vDSP; capture uses ScreenCaptureKit or AVAudioEngine; output uses raw UDP sockets; device info uses HTTP to the controller; discovery uses Network.framework. `Package.swift` has zero dependencies.

**Tolerant configuration.** `AppConfig` decodes field by field with defaults, so older config files keep working after upgrades and a mistyped new field does not invalidate the rest. `sanitized()` clamps every numeric range (pixel count 1...2048, brightness 5%...92%, FPS 15...60, PSU values, ...).

**App state in one place.** Because the project builds with Command Line Tools only (where SwiftUI's `@State` macros are unavailable), the app uses an AppKit `NSApplicationDelegate` hosting an `NSHostingView`, with all state in `AppModel` (`@Published`) and bindings created through `model.cfg(...)`.

**First-run experience as testable logic.** The wizard's rules (host normalization, validation, clamping, step gating, finalize) live in `DJLightEngineCore/FirstRunSetup.swift` and are covered by unit tests; `SetupWizardView.swift` is a thin SwiftUI layer over `SetupWizardState` and `AppModel` methods. `firstRunCompleted` in the config gates the wizard on launch; Settings can re-open it at any time.

**Offscreen snapshots.** `DJLightEngine --snapshot <dir>` renders every page (and the wizard) to PNG without a window server or screen-recording permission. `DJLE_CONFIG_DIR` lets it run against an empty config directory.

## Threading and lifecycle (app)

- `AppModel.start()` loads config, starts the Rekordbox monitor and the render timer, and decides whether to show the wizard.
- WLED discovery and HTTP probes are async; results update `@Published` fields on the main queue.
- DDP transport adapts: send latency > 8 ms or send errors skip frames; after recovery it ramps back to the configured FPS.
- Diagnostics scenarios run sequentially, 6 s each, and write `scenario_results.json`.

## Where to look first

| You want to change... | Start in |
| --- | --- |
| Colors / motion of a genre | `GenreProfiles.swift`, `GenreEngine.swift` |
| Beat or section detection | `SpectrumAnalyzer.swift`, `BeatTracker.swift`, `SectionDetector.swift` |
| DDP packet format or pacing | `DDPProtocol.swift`, `Services/DDPTransport.swift` |
| WLED HTTP / discovery | `Services/WLEDClient.swift`, `Services/WLEDDiscovery.swift` |
| First-run wizard | `FirstRunSetup.swift`, `Views/SetupWizardView.swift`, `AppModel.swift` |
| Config fields | `Models.swift` + `Tests/.../SetupWizardTests.swift` / `AppConfigCompatibilityTests.swift` |
