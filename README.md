# Battery Alert (v2a: the Bat)

Menu bar app. When the battery drops to a level you choose, a pixel bat flies into the bottom
right corner and stays until you plug in. See [SPEC_v2a.md](SPEC_v2a.md) for behaviour and
[DESIGN_v2a.md](DESIGN_v2a.md) for the UI (Paper file "BatteryApp"). v1: [batterySpec.md](batterySpec.md).

## Build and run

```bash
./build.sh                 # builds build/Battery Alert.app
./build.sh --install       # also copies it to ~/Applications (use this copy for Launch at login)
open "build/Battery Alert.app"
open "build/Battery Alert.app" --args --test-bat   # plays the test cycle on launch
open "build/Battery Alert.app" --args --settings   # opens Settings on launch (also --about)
"build/Battery Alert.app/Contents/MacOS/BatteryAlert" --render-ui /tmp/ui   # PNGs of every screen
swift test                 # alert and bat logic tests
```

## Layout

- `Sources/BatteryAlertCore/AlertEngine.swift`: once per threshold per discharge, reset on plug-in.
- `Sources/BatteryAlertCore/BubbleBrain.swift`: which thought-bubble line the bat says (pools, tone, shake-line pacing, no repeats). Unit tested.
- `Resources/copy.json`: the bubble lines. Edit and rebuild; no code changes needed.
- `BatAssets/bubble_amber.png`, `bubble_red.png`: bubble art (56 x 34 px). The current files are placeholders; drop in the real art under the same names.
- `Sources/BatteryAlertCore/BatDirector.swift`: when the bat arrives, shakes and leaves (shoo, return timer, 80% unplug nudge). Unit tested.
- `Sources/BatteryAlert/BatOverlay.swift`: overlay window (bat + thought bubble), animation phases, flight paths, click-through hit testing.
- `Sources/BatteryAlert/BatSprites.swift`: loads `BatAssets/frames` (copied into the app by `build.sh`). Frames can be redrawn as long as names and the 40x24 size stay the same.
- `Sources/BatteryAlert/Chirp.swift`: synthesised 8-bit chirp.
- `Sources/BatteryAlert/BatteryMonitor.swift`: settings, persistence, battery polling, wake handling.
- `Sources/BatteryAlert/PowerSource.swift`: IOKit battery reading.
- `Sources/BatteryAlert/Theme.swift`: colours, fonts (bundled from `Resources/Fonts`, OFL) and the custom controls.
- `Sources/BatteryAlert/PopoverView.swift`: menu bar popover with the gauge and bat.
- `Sources/BatteryAlert/SettingsView.swift`, `Windows.swift`: Settings (Alerts / Bat / General) and About windows.
- `Sources/BatteryAlert/BatPortrait.swift`: the cropped bat used inside the UI (`idle_0`, `idle_1`, `sleep_0`).
- `Sources/BatteryAlert/UISnapshots.swift`: the `--render-ui` dev aid.
- `Sources/BatteryAlert/LoginItem.swift`: launch at login.
