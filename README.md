# Skydimo SK0L27 plugin for SignalRGB

SignalRGB device plugin for the four-zone, 27-inch Skydimo SK0L27 monitor light strip.

[![Add this repository to SignalRGB](https://raw.githubusercontent.com/SRGBmods/QMK-Images/main/images/add-to-signalrgb.png)](https://srgbmods.net/s?p=addon/install?url=https://github.com/DustyDongo/Skydimo-Plugin-for-SignalRGB)

## Supported hardware

- Model: `SK0L27`
- USB ID: `VID 1A86 / PID 7523` (CH340 serial adapter)
- Serial settings: `115200 8-N-1`
- Layout: four SignalRGB subdevices
  - CH1: 17 LEDs
  - CH2: 31 LEDs
  - CH3: 17 LEDs
  - CH4: 31 LEDs
- Total: 96 LEDs

## Installation

1. Click **Add to SignalRGB** above and allow the addon installation.
2. Restart SignalRGB if prompted. The four zones appear first. Color output begins approximately 35 seconds after the plugin initializes, allowing SignalRGB's startup serial discovery to finish.

The repository intentionally contains only one JavaScript device plugin. SignalRGB scans every `.js` file in an addon as a potential device plugin, so helper libraries and unrelated device plugins must not be stored here.

## What changed from upstream

- Dedicated configuration for SK0L27; model detection is not required.
- Creates CH1-CH4 immediately, before serial connection retries.
- Uses the COM port already assigned to the plugin by current SignalRGB versions.
- Limits output to 20 FPS so 96-LED frames use only about half of the 115200-baud link capacity.
- Reconnect attempts are rate-limited so a missing or busy port cannot freeze SignalRGB.
- Detects failed color writes and backs off before retrying without closing the native serial handle from SignalRGB's render thread.
- Gives SignalRGB's generic serial discovery time to finish before the plugin opens the port or sends frames.
- Correct 96-LED Adalight packet and shutdown-color handling.
- Correct LED naming for all four segments.
- Removed SK0902 and WLED text JavaScript files that were being scanned as device plugins and could crash plugin discovery.

## Compatibility

Test targets: SignalRGB 2.5.74, 2.5.80, and 2.5.86 on Windows with SK0L27.

The plugin has no background helper. If Windows itself refuses to open the COM port, the SignalRGB serial API cannot reset the Windows device.

SignalRGB officially supports persistent custom plugins overriding built-in plugins, but future application versions may change the plugin API. If that happens, update this repository rather than copying helper JavaScript files into the addon.
