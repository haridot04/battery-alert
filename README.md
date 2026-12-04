# Battery Alert

When your Mac's battery gets low, a bat shows up. It waits in the corner of your screen until you plug in.

**[See it in action](https://haridot04.github.io/battery-alert/)**

![A pixel bat flies into the corner of the screen at 20% battery and thinks "Psst. Snack time? Cable, please."](docs/images/hero.gif)

## Install

Paste this in Terminal:

```bash
git clone https://github.com/haridot04/battery-alert && battery-alert/build.sh --install
```

Then open **Battery Alert** from the Applications folder in your home folder. You need macOS 13 or later and Apple's developer tools (`xcode-select --install`).

## What the bat does

- **Visits when you're low.** It comes at 20%, 10% and 3%, or at any levels you choose.
- **Gets more dramatic.** Its lines change as the battery drops, and it shakes with every 1% you lose.
- **Leaves when you plug in.** Or click it to send it away for 10 minutes.
- **Tells you when to unplug.** It comes back once you're charged to 80%. You can change the level or turn this off.
- **Stays out of the way.** Clicks go straight through to your apps, except on the bat itself.

![The bat at 20%, 10% and 3% battery, with a more dramatic line each time](docs/images/moods.png)

## In your menu bar

See your battery level, the time left and when the bat will visit next.

![The menu on battery, on low battery and while charging](docs/images/menu.png)

## Make it yours

Choose when the bat arrives, how long it stays away and how big it is. You can also turn off its chirp, have it fade in instead of flying, or start it when you log in.

![The Alerts settings, with the bat sitting on top of the window](docs/images/settings.png)

## Development

See [SPEC_v2a.md](SPEC_v2a.md) for behaviour and [DESIGN_v2a.md](DESIGN_v2a.md) for the UI (Paper file "BatteryApp"). v1: [batterySpec.md](batterySpec.md).

### Build and run

```bash
./build.sh                 # builds build/Battery Alert.app
./build.sh --install       # also copies it to ~/Applications (use this copy for Launch at login)
open "build/Battery Alert.app"
open "build/Battery Alert.app" --args --test-bat   # plays the test cycle on launch
open "build/Battery Alert.app" --args --settings   # opens Settings on launch (also --about)
"build/Battery Alert.app/Contents/MacOS/BatteryAlert" --render-ui /tmp/ui   # PNGs of every screen
swift test                 # alert and bat logic tests
```

### Layout

- `Sources/BatteryAlertCore/AlertEngine.swift`: once per threshold per discharge, reset on plug-in.
- `Sources/BatteryAlertCore/BubbleBrain.swift`: which thought-bubble line the bat says (pools, tone, shake-line pacing, no repeats). Unit tested.
- `Resources/copy.json`: the bubble lines. Edit and rebuild; no code changes needed.
- `BatAssets/bubble_amber.png`, `bubble_red.png`: bubble art (56 x 34 px).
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

## License

[MIT](LICENSE). The fonts in `Resources/Fonts` are under the SIL Open Font License.
