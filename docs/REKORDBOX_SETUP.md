# Rekordbox Setup

DJ Light Engine captures audio from Rekordbox using macOS **ScreenCaptureKit** at the application level. It records only the audio of the Rekordbox app, not your screen and not system-wide audio.

## 1. Install Rekordbox

Any recent Rekordbox 6/7 version should work. The app identifies Rekordbox by bundle identifier, defaulting to:

```
com.pioneerdj.rekordboxdj
```

You can check the actual bundle ID of your installation in **Settings → Rekordbox Bundle ID**, or with:

```bash
mdls -name kMDItemCFBundleIdentifier -raw "/Applications/Rekordbox 7.app"
```

The app also detects Rekordbox starting and quitting through `NSWorkspace` notifications, with a 5-second fallback check.

## 2. Permissions

On first launch (or when capture starts), macOS asks for **Screen & System Audio Recording** permission.

1. Open **System Settings → Privacy & Security → Screen & System Audio Recording**.
2. Enable **DJ Light Engine**.
3. Restart the app when macOS asks. Permission changes to screen capture normally require the process to restart.

The wizard's step 2 and the Diagnostics page explain the state and offer a button to open the right settings pane.

### Ad-hoc signature and permissions

If you built the app yourself, or installed a new release, macOS treats it as a new binary and the old permission no longer applies. Typical symptom: the checkbox is still ticked, but the app says it is waiting for permission.

Fix:

```bash
tccutil reset ScreenCapture com.djlightengine.app
```

Then open the app, trigger the request, enable it in System Settings and restart the app.

## 3. Capture state machine

The app shows the current state on the Dashboard:

```
Rekordbox not running
  → Waiting for Rekordbox
  → Rekordbox found
  → Requesting audio capture permission
  → Connecting audio
  → Connected · no sound yet
  → Receiving music
```

Error branches: `Audio interrupted → reconnecting (exponential backoff, 0.5 s up to 10 s)` and `Audio capture failed`.

- A watchdog treats 1.6 s without audio buffers as an interruption and reconnects.
- If the stream is connected but silent (paused, muted, very low volume), the app keeps the connection and the light goes to a low-brightness idle look instead of flashing.
- When Rekordbox quits, capture stops and the stream is released.

## 4. Daily use

1. Open Rekordbox.
2. Open DJ Light Engine (or the other way around).
3. Play music.

There is no input selector or start button for the default capture mode.

## 5. Loopback input (alternative)

If ScreenCaptureKit capture does not work for you, the app can read from a virtual audio loopback device such as BlackHole. The app does not install or configure BlackHole.

Outline:

1. Install BlackHole (e.g. 2ch) from its official source.
2. In **Audio MIDI Setup**, create a **Multi-Output Device** that includes both your speakers/headphones and BlackHole 2ch, and set it as the system output.
3. Set that Multi-Output Device as the output in Rekordbox's audio preferences.
4. In DJ Light Engine **Settings**, set capture mode to **Loopback input** and choose BlackHole 2ch.

Loopback mode is only usable once the Diagnostics page shows audio levels from the chosen device.

## 6. What the analysis does (and does not do)

- Everything runs locally with Accelerate/vDSP. Audio never leaves the Mac.
- FFT 2048 points, hop 512 (~93.75 frames/s at 48 kHz), RMS/peak/dBFS and silence detection.
- Configurable bands: Sub 20–60 Hz, Bass 60–250 Hz, Mid 250–4000 Hz, High 4000–20000 Hz.
- Beat tracking with autocorrelation and tempo priors, with continuity constraints; BPM can be locked manually on the Analysis page.
- Section detection (Ambient / Groove / Build / Drop / Break / Transition) reacts to changes that have already happened; it does not predict upcoming drops from the track waveform. Rekordbox pre-analysis is not read.

## Status

The ScreenCaptureKit path was exercised in earlier 1.0 development, but the 2.0 build has not been re-validated end-to-end with live Rekordbox playback by the maintainers. The A–G compatibility scenarios on the Diagnostics page are provided for you to run and record on your own setup. See [TESTING.md](TESTING.md).
