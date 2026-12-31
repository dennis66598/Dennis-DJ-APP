# Quick Start

This walks through the first-run Setup Wizard. It takes about five minutes if you have a WLED controller; you can skip the hardware and audio steps and come back later.

The app is a light engine: it listens to music playing in Rekordbox (or another selected input), analyzes it locally, and streams colors to a WLED controller over DDP. It does not play music and does not change your audio routing.

## Before you start

Optional but recommended for first-run testing:

- A WLED controller on the same Wi-Fi network as your Mac, with a strip connected.
- Rekordbox installed (the default bundle ID is `com.pioneerdj.rekordboxdj`).

Without hardware you can still go through every screen; the connection test and strip test will simply report that no controller answered.

## The 12 steps

The wizard shows a checklist on the left. You can click back to any step you already passed.

| Step | What it does | Hard requirement? |
| --- | --- | --- |
| 1. macOS check | Confirms macOS 14+, architecture, app version and where the config file lives | Must be macOS 14+ |
| 2. Audio permission | Explains and checks **Screen & System Audio Recording** permission for Rekordbox audio capture | Skippable; needed for live capture |
| 3. Discover WLED | Searches the local network (Bonjour / mDNS) for WLED controllers | Skippable |
| 4. Manual IP | Lets you type the controller address, e.g. `192.168.1.50` or `wled.local` | Needs a valid address to advance; there is also a skip button |
| 5. Test connection | Fetches `/json/info` and `/json/config` from the controller and shows firmware, LED type, GPIO and pixel count | Must pass, or explicitly skip |
| 6. Strip model | Picks a preset: WS2815 12 V (60 LEDs/m), WS2815 12 V (96 LEDs/m), WS2812B 5 V, SK6812 5 V, or custom | Defaults are fine for most setups |
| 7. Pixel count | Number of LEDs on the strip; `Use controller pixels` copies what WLED reports | Clamped to 1...2048 and to "Max supported LEDs" |
| 8. Color setup | RGB vs RGBW, and color order (GRB / RGB / BRG / BGR) | Defaults: RGB, GRB |
| 9. Max brightness | Master brightness cap, 5%...92% | Clamped |
| 10. Strip test | Sends a short test pattern over DDP to confirm data reaches the strip | Skippable |
| 11. Audio test | Checks whether audio is reaching the analyzer (levels / capture state) | Skippable |
| 12. Finish | Saves the configuration and marks first-run complete | Final step |

A few notes:

- **Step 1** shows the config path. All settings stay on this Mac.
- **Step 2**: macOS only lets you toggle the permission in System Settings → Privacy & Security → Screen & System Audio Recording. After changing it, macOS requires the app to restart before capture works. The Diagnostics page has a button to open the right System Settings pane.
- **Step 5**: if you do not have a controller yet, click **Skip this step**. You can test the connection later from the **WLED Device** page.
- **Step 6–8**: the chosen chipset fills in sensible defaults (voltage, LEDs/m, color order, current per channel). You can override any of them. The current output always sends 3-channel RGB over DDP; RGBW strips work in RGB mode (the white channel is not driven separately) — set the matching type in WLED and judge the result on the strip.
- **Step 9**: 92% is a hard ceiling in the renderer regardless of what the config says. A lower cap keeps brightness and PSU load safer in small rooms.
- **Step 10**: this only sends DDP frames. If the strip stays dark, see [WLED_SETUP.md](WLED_SETUP.md) and [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
- **Step 11**: audio capture requires permission from step 2 and something playing (start Rekordbox or select a loopback device in Settings).

When you click **Finish and Start**, the wizard closes and the main window opens on the Dashboard.

## After setup: the daily flow

1. Start Rekordbox.
2. Start DJ Light Engine (either order works).
3. Play music. The engine detects Rekordbox, captures its audio, analyzes it, and drives the strip.

No manual input selection, no "start" button. If nothing is playing, the strip goes to a low-brightness idle look.

## The main pages

See the screenshots in `docs/screenshots/` and the page list in the [README](../README.md#screens).

- **Dashboard** — current profile and state, quick actions, strip test pattern, emergency blackout.
- **Genre Studio** — 8 profiles (7 built-in + custom). `Auto Lighting` on: the engine follows energy sections (Groove / Build / Break / Drop). Off: the current state is locked.
- **Scenes** — the original RED 1.0 manual scenes (Tech House classic) and palette editing.
- **Analysis** — live spectrum, BPM, beat phase, section, and manual BPM lock.
- **WLED Device** — controller address, connection test, LED count, chipset, power budget.
- **Diagnostics** — A–G compatibility scenarios, environment report, permission helpers.
- **Settings** — capture mode, Rekordbox bundle ID, FPS, launch at login, re-run Setup Wizard.

## Safety in one paragraph

LED strips get hot and draw real current. Keep the PSU budget honest, leave headroom, never power a 12 V strip from 5 V or the reverse, and do not wire mains voltage yourself. The app limits output but cannot protect against wrong wiring or an undersized power supply. Read [SAFETY.md](SAFETY.md).
