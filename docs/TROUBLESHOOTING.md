# Troubleshooting

## The app will not open

**"cannot be opened because the developer cannot be verified"**
The release build is ad-hoc signed and not notarized. Right-click (Control-click) the app in Applications and choose **Open**, then confirm. Do not disable Gatekeeper system-wide.

**"DJ Light Engine is damaged and should be moved to the Trash"**
Usually this means the download was incomplete or modified. Verify `shasum -a 256 -c SHA256SUMS.txt` and download again. If you built the app from source, rebuild with `make app`. Only as a last resort, for a build you trust, remove the quarantine flag from that one app:

```bash
xattr -dr com.apple.quarantine "/Applications/DJ Light Engine.app"
```

## The Setup Wizard keeps appearing

The wizard is shown when `firstRunCompleted` is false in `config.json`. It is set to true when you click **Finish and Start** on step 12. If you close the app before finishing, the wizard appears again next launch.

- If you use `DJLE_CONFIG_DIR`, make sure you launch the app with the same value each time; each directory has its own config.
- To finish later: go to step 12 through the Next buttons (skippable steps can be skipped) and click **Finish and Start**.

## Audio capture problems

**"Waiting for permission" although the checkbox is already on**
The ad-hoc signature ties the permission to the exact binary. Reset and re-grant:

```bash
tccutil reset ScreenCapture com.djlightengine.app
```

Then open the app, let it request permission, enable it in System Settings → Privacy & Security → Screen & System Audio Recording, and restart the app.

**Capture says connected but no music is received**
- Make sure the music is actually playing inside Rekordbox and its output device is active.
- Pause/mute maps to the idle state by design; check the Analysis page for a moving level meter.
- Confirm the Rekordbox bundle ID in Settings matches your installed version (`com.pioneerdj.rekordboxdj` for Rekordbox 7).
- Rekordbox updates can change capture behavior; try the loopback mode described in [REKORDBOX_SETUP.md](REKORDBOX_SETUP.md#5-loopback-input-alternative).

**Loopback mode has no signal**
Check the Audio MIDI Setup multi-output device, that Rekordbox outputs to it, and that BlackHole 2ch is selected in Settings. The Diagnostics page shows input levels.

## WLED and strip problems

**Connection test fails**
- Open `http://<controller-ip>/json/info` in a browser on the Mac. If that fails, the problem is network-level (wrong IP, different VLAN, AP isolation, guest Wi-Fi client isolation).
- Check the Mac firewall for local network access.
- Try the IP address instead of `wled.local` (mDNS may not cross VLANs).

**Connection test succeeds but the strip does nothing**
- In WLED, confirm LED type (WS281x), length and GPIO match your wiring.
- WLED should switch to "Live" mode while the app is sending. If it does not, UDP may be blocked even though HTTP works.
- Confirm the app's pixel count is not larger than the strip (extra data is ignored but wrong counts can make parts dark).
- Run the test pattern in the wizard step 10 or the WLED Device page.

**Colors are swapped** (red shows as green, etc.)
Set the color order in the app (wizard step 8 or WLED Device) to match WLED's color order. Both sides should agree; the common order is GRB.

**Flickering or stuttering**
- Weak Wi-Fi: move the AP, use 2.4 GHz, reduce interference, or set FPS to 30 in Settings if you raised it to 45/60.
- The sender already skips frames when sends exceed 8 ms; the status bar shows the effective send rate.
- Check the power supply: voltage sag on long strips causes flicker at high brightness.

**Strip is dimmer than expected**
Power limiting may be active. The WLED Device page shows the estimated full-white current and whether it exceeds the budget. Raise `psuRatedAmps` / reserve only if your PSU really supports it.

## Build problems

**`plugin for module 'TestingMacros' not found`**
You are using Command Line Tools only. Run `make test` (which calls `scripts/run_tests.sh`), or install full Xcode.

**SwiftUI macro errors (`@State`, `@StateObject` etc.)**
The project deliberately avoids these macros so it builds with Command Line Tools. If you add UI code, follow the `AppModel` + `cfg(...)` pattern used in the existing views.

**`make app` fails at codesign**
Codesign is part of every macOS install. Check `xcode-select -p` and `codesign --version`. If you only need the raw binary, run `swift build -c release` and use `.build/release/DJLightEngine`.

## Config problems

**Reset everything**

```bash
mv "$HOME/Library/Application Support/DJLightEngine" "$HOME/Library/Application Support/DJLightEngine.bak"
```

The next launch starts fresh with the Setup Wizard. The old directory keeps your logs and reports for inspection.

**Corrupt or hand-edited config**
The decoder tolerates missing, unknown and mistyped fields (they fall back to defaults) and clamps out-of-range numbers. If the JSON is structurally invalid, the app falls back to a default config rather than crashing.

## Getting help

Open an issue with the bug report template and include your app version, macOS version and the relevant lines from `djlightengine.log`. Remove personal data first: local IPs, Wi-Fi names, device names and file paths with your username.
