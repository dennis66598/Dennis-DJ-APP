# Hardware Setup

## What you need

| Part | Notes |
| --- | --- |
| Mac | macOS 14+, Apple Silicon for prebuilt releases |
| ESP32 board with WLED | ESP32 / ESP8266 flashed with WLED (0.13 or later recommended). The reference setup used a GLEDOPTO GL-C-016WL-D, but any WLED board with a level shifter works |
| Addressable LED strip | WS2815 (12 V) is the reference strip: 3 m, 60 LEDs/m = 180 pixels. WS2812B (5 V) and SK6812 (5 V) are selectable presets |
| Power supply | Matched to the strip voltage and current. For 180 × WS2815 at 12 V, the app defaults to a 12 V / 138 W / 11.5 A budget at 80% reserve |
| Wi-Fi | ESP32 and Mac on the same 2.4 GHz/local network |

The app does not sell, provide or endorse specific hardware; alternatives work as long as WLED accepts DDP.

## Wiring checklist

1. **Power the strip and the ESP32 from a suitable power supply.** Do not power a 1 m+ strip through the ESP32's USB or 5 V pin.
2. **Connect the data line to the ESP32's data pin** (GPIO16 on the GLEDOPTO reference board; use whatever your WLED config sets).
3. **Share grounds** between the ESP32 and the LED strip power supply.
4. **Use a level shifter** (3.3 V → 5 V) if your strip expects 5 V data; many boards include one.
5. **Double-check polarity** before applying power. Reversing 12 V destroys the strip instantly.
6. **Do not connect mains voltage yourself** unless qualified. Use a certified plug-in power supply.

## Strip presets in the app

The Setup Wizard (step 6) offers these presets:

| Preset | Voltage | LEDs/m | Strip length | Default order | Default mA per channel |
| --- | --- | --- | --- | --- | --- |
| WS2815 (60/m) | 12 V | 60 | 3 m (180 px) | GRB | 15 |
| WS2815 (96/m) | 12 V | 96 | 3 m (288 px) | GRB | 15 |
| WS2812B | 5 V | 60 | 3 m (180 px) | GRB | 20 |
| SK6812 | 5 V | 60 | 3 m (180 px) | GRB | 15 (RGBW default) |
| WS2811 | 12 V | 60 | via custom | GRB | 18 |

The 15 mA per channel figure is a conservative value for WS2815. Use the actual datasheet value if you want tighter power budgeting. All of these values are editable in the WLED Device page and stored in `config.json`.

## How many LEDs?

`ledCount` is the number of pixels on the strip, not the number of meters. For a 3 m strip at 60 LEDs/m that is 180. In the wizard and in the WLED Device page, "Use controller pixels" copies the count that WLED reports.

The renderer resizes at runtime when you change the count; nothing is hard-coded to 180. Config values are clamped to 1...2048, and the UI offers quick buttons for 3 m / 4 m / 5 m at 60 LEDs/m (180 / 240 / 300).

## Power budget

The app estimates worst-case current as:

```
current_full_white = ledCount × channels × mA_per_channel / 1000
usable_current    = psu_rated_amps × psu_reserve_percent / 100
```

If the estimate exceeds the usable current, every frame is scaled down proportionally and the UI shows that power limiting is active. Example: 300 pixels × 3 channels × 15 mA = 13.5 A, which exceeds the default 11.5 A × 80% = 9.2 A budget, so the frame is scaled to about 0.68×.

This is an estimate, not a measurement. Measure real current with a clamp meter if you run long strips near the PSU limit.

## Placement and heat

- WS2815 runs at 12 V and gets warm at high brightness. Mount it on aluminium profile or another surface that can take heat; do not coil a lit strip or cover it with fabric.
- The default master brightness is 85%, and the renderer enforces a 92% ceiling.
- The engine intentionally avoids continuous fast strobing: impacts are short envelopes with cooldowns, R&B and Amapiano profiles disable flashing impacts entirely, and warm-white accents respect a minimum 0.30 s interval.

## Reference setup used for development

- 3 m WS2815, 12 V, 60 LEDs/m, 180 pixels
- ESP32 + WLED over Wi-Fi, DDP port 4048
- Mac running macOS 14+

**Status:** the hardware above is the design target. The 2.0 code path has not been validated end-to-end against a physical controller and strip by the maintainers. See [TESTING.md](TESTING.md) for what that means.
