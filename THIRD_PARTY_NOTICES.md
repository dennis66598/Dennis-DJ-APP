# Third-Party Notices

DJ Light Engine has **no third-party package dependencies**. `Package.swift` declares no `dependencies`, and there is no `Package.resolved`.

It links only against Apple system frameworks shipped with macOS:

| Framework | Used for |
| --- | --- |
| Foundation / Combine | Model, configuration persistence, timers, state publishing |
| Accelerate (vDSP) | FFT and spectrum analysis |
| AVFoundation / CoreMedia | Audio capture, loopback input, PCM decoding |
| ScreenCaptureKit | App-level audio capture of Rekordbox |
| Network | Bonjour discovery of WLED devices |
| AppKit / SwiftUI | macOS user interface |
| UniformTypeIdentifiers / OSLog | File types and logging |

The unit tests use **Swift Testing**, which is bundled with the Swift toolchain (Xcode 16 / Swift 6 and the matching Command Line Tools).

## Firmware and external tools (not bundled)

- **WLED** — open-source ESP8266/ESP32 firmware used on the controller. It is installed and licensed separately by the user (https://github.com/wled/WLED, EUPL-1.2).
- **Rekordbox** — Pioneer DJ software; not bundled, not affiliated with this project.
- **BlackHole** — optional virtual loopback audio driver; not bundled, not installed by this project.

Product names are used only to describe compatibility. No third-party source code is copied into this repository.
