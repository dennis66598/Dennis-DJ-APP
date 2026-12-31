# Security Policy

## Supported versions

| Version | Supported |
| --- | --- |
| 2.0.x | Yes |
| < 2.0 | No |

## Reporting a vulnerability

Please report security issues privately using GitHub's [private vulnerability reporting](https://github.com/dennis66598/Dennis-DJ-APP/security/advisories/new) on this repository. Do not open a public issue for a vulnerability.

Include: affected version, macOS version, reproduction steps, and the impact you believe it has. You can expect an initial response within about 7 days. This is a small volunteer-maintained project, so fixes are best-effort.

## Scope and threat model

DJ Light Engine is a local macOS app. Its security-relevant surface is small:

- **No network services are exposed.** The app opens outbound connections only: UDP to the WLED controller you configure (DDP, default port 4048) and HTTP requests to the WLED controller's `/json` endpoints for device information. Bonjour discovery uses mDNS on the local network.
- **No telemetry, no analytics, no cloud audio processing.** Audio is analyzed on-device with Accelerate/vDSP.
- **Capture is scoped to the selected app or input device.** ScreenCaptureKit capture includes only the Rekordbox application's audio; the loopback mode reads the input device you select.
- **Configuration is plain JSON** at `~/Library/Application Support/DJLightEngine/config.json`. No credentials, tokens or API keys are stored by the app.
- **The app is ad-hoc signed, not notarized.** Verify the SHA-256 checksum from the release page before running a downloaded build. If you build from source, run `make app` yourself.

## Out of scope

- Malicious WLED firmware or devices on your LAN.
- Physical/electrical safety of LED strips and power supplies. See `docs/SAFETY.md`; mains wiring is not part of this project.
- Denial of service from unusual audio input or crafted config files (the app clamps config values, but a malformed local config is not treated as a vulnerability).
- Issues in Rekordbox, WLED firmware, BlackHole or macOS itself.

## A note on the release artifacts

If you believe a published release asset does not match the source in this repository, please report it privately so it can be rebuilt and replaced.
