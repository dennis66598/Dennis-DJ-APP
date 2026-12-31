# WLED Setup

DJ Light Engine sends **DDP** packets over UDP port **4048** directly to the WLED controller. It does not flash or modify the controller.

## 1. Flash WLED on the ESP32

Follow the official WLED documentation for your board: <https://kno.wled.ge/basics/install/>

WLED 0.13 or later is recommended (it includes the DDP receiver by default). No WLED build with special features is required.

## 2. Connect WLED to Wi-Fi

Use the WLED mobile app or the captive portal (connect to the `WLED-AP` hotspot and open `http://4.3.2.1`). Give the controller a stable address: either a DHCP reservation on your router or a static IP in WLED's network settings.

Write down the controller's IP address (for example `192.168.1.50`). The hostname `wled.local` also works if your network resolves mDNS.

## 3. Configure the LED strip in WLED

In WLED's **Config → LED Preferences**:

| Setting | Value for the reference strip |
| --- | --- |
| LED voltage | 12 V (or 5 V for WS2812B/SK6812) |
| LED output | `WS281x` (works for WS2815 and WS2812B); `SK6812` for SK6812 |
| Color order | `GRB` (most strips; change here if colors look swapped) |
| Length | 180 for 3 m at 60 LEDs/m |
| GPIO | 16 on the GLEDOPTO GL-C-016WL-D reference board; check your board |
| Maximum current | Set a value that is safe for your PSU; WLED will limit brightness itself |

Optional but useful: give the controller a recognizable name under **Config → User Interface → Device name**. The app shows it after a successful connection.

The app can read this configuration: the wizard's connection test calls `/json/info` and `/json/config` and displays firmware, LED type, GPIO and pixel count.

## 4. Check that WLED accepts realtime data

DDP is a realtime protocol: while the app is sending, WLED shows "Live" mode. When the app stops sending, WLED returns to its own effect after the realtime timeout.

You can test DDP without the app using WLED's own tools or any DDP sender. If you need to isolate a problem, check:

1. The Mac and the controller are on the same network (guest Wi-Fi / AP isolation often blocks UDP).
2. `http://<controller-ip>/json/info` opens in a browser on the Mac.
3. The controller's LED configuration matches the strip (length, type, GPIO).

## 5. Point the app at the controller

Use the Setup Wizard (steps 3–5) or the **WLED Device** page:

1. **Search**: the app uses Bonjour (`_wled._tcp` / mDNS) to list WLED devices on the local network. Click **Use** on your device.
2. Or type the address (`192.168.1.50` or `wled.local`) and click **Verify and read device info**.
3. If the connection succeeds, click **Use controller pixels** to sync the pixel count, then **Test pattern**.

The address is stored in `config.json` as `wledHost` (port `wledPort`, default 4048). It is never sent anywhere else.

## DDP details

- Each frame is encoded as DDP packets to `wledHost:4048`.
- Packet header: 10 bytes — `0x40`, sequence (1...15), `0x01`, `0x01`, 4-byte big-endian offset, 2-byte big-endian payload length.
- Up to 1,440 bytes (480 pixels) per packet; strips of 300 pixels or fewer fit in a single packet.
- Frames are sent from a dedicated high-priority timer at 30, 45 or 60 FPS (default 30). If a send takes longer than 8 ms or fails, the sender skips frames automatically (down to every 4th frame) and recovers progressively after the network stabilizes.

## Common problems

| Symptom | Likely cause |
| --- | --- |
| Connection test times out | Wrong IP, different Wi-Fi/VLAN, AP isolation, firewall blocking local UDP |
| Device found by mDNS but HTTP fails | Controller on another subnet, or mDNS reflector across VLANs |
| Connection works but strip stays dark | GPIO/length/type wrong in WLED; data wire not connected; WLED does not show "Live" |
| Colors look swapped (red appears green) | Color order mismatch. Change it in WLED or in the app's color setup step |
| Flicker or laggy updates | Weak Wi-Fi signal; lower FPS in Settings; check 2.4 GHz interference |

This list is general WLED guidance. Actual DDP delivery from the app to a physical controller has not been verified by the maintainers; see [TESTING.md](TESTING.md).
