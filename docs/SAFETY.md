# Safety

Read this before connecting a strip. The software includes brightness and current limits, but it cannot see your wiring, your power supply, or the heat around your strip.

## Electrical safety

- **Use a certified plug-in power supply** with the correct voltage and enough current for your strip. Do not wire mains voltage yourself.
- **Never connect a 12 V strip to a 5 V supply** (it will not light properly) or a 5 V strip to 12 V (it will be destroyed instantly).
- **Do not power a long strip through the ESP32's USB port or 5 V pin.** Feed the strip power directly from the PSU, and share ground with the ESP32.
- **Check polarity** before applying power.
- **Fuse or limit** large 12 V installations. A short on a high-current 12 V supply can start a fire.
- Do not exceed the strip's rated current per injection point; long strips need power injection at both ends or in the middle.

## Heat and placement

- Addressable LEDs get hot at full brightness, especially WS2815 at 12 V. Mount the strip on a heat-tolerant surface (aluminium profile is common) and do not coil or cover a lit strip.
- Keep strips away from flammable materials, curtains and children/pets.
- Do not use a coiled strip as a "lamp" at high brightness for long periods.

## Software limits in DJ Light Engine

| Protection | Default |
| --- | --- |
| Master brightness cap | 85% default, hard ceiling 92% in the renderer |
| Brightness clamping | Config values are clamped to 5%...92% |
| Power limiting | Estimated full-white current is compared to `psu_rated_amps × reserve%`; frames are scaled down when over budget |
| Impact pulses | Short envelopes (≤ 4.5 s) with cooldowns (≥ 3 s) |
| Flash-free profiles | R&B and Amapiano disable impact flashing entirely |
| Warm-white accent strobe guard | Minimum 0.30 s interval between accents |
| Silence | Low-brightness idle instead of random flashing |
| Blackout | One-click "all off"; DDP connection stays up |

These limits reduce risk; they do not replace a correctly sized PSU and sound wiring.

## Photosensitivity

Some lighting patterns flash. Even with the built-in limits, if you or anyone nearby is sensitive to flashing lights, use a static or low-brightness scene, keep `Auto Lighting` off, and avoid profiles with impact flashes (EDM / POP). Stop using the lighting if anyone feels unwell.

## Wi-Fi and privacy

- The app talks only to the controller address you enter and to local mDNS. It has no telemetry and does not upload audio, config or logs.
- Your config file can contain your controller's IP address. Do not paste it publicly without redacting it.

## No warranty

The software is provided under the MIT License, "as is", without warranty of any kind. See `LICENSE`. You are responsible for the electrical and thermal safety of your own hardware setup.
