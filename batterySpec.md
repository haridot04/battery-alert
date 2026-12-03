# Battery Alert: v1 Spec

## Purpose
A small native macOS menu bar app that warns me when my battery drops to levels **I** choose. macOS only warns at fixed levels (20% and 5%), and I want to set others (for example 10% and 3%). I'm building this myself rather than using an existing product.

## v1 philosophy
v1 is a **personal prototype**. It is for me, on my own Mac, to build confidence in the idea. No public release concerns, no polish for other people. Anything that is not needed to test the core idea goes to the v2 list.

## Core feature
**User-defined low-battery thresholds.** A warning fires when the battery drops to or below a level I set.

## How v1 works

### Menu bar
- Battery icon plus current percentage in the menu bar.
- Clicking it opens a small settings panel.

### Thresholds
- A flexible list of any number of values from 1 to 99%.
- Default list: 20, 10, 3.
- Add and remove values from the panel.
- Saved locally and persisted between launches.

### When an alert fires
- Only while the Mac is **unplugged**.
- When the level drops to or below a threshold.
- **Once per threshold per discharge.** Each threshold fires a single time.
- Plugging in resets all thresholds, so they work again next discharge.
- If several thresholds are crossed at once (for example after sleep), one alert fires, not several.

### What an alert looks like
- System notification: "Battery at X%. Plug in your charger."
- Sound.
- Optional floating popup window that grabs focus, controlled by a toggle in the panel (on by default). Added because a notification alone is easy to miss at very low levels. To confirm after real use.

### Panel controls
- Threshold list with add and remove.
- Popup toggle.
- Test alert button.
- Quit button.

## Tech
- Swift and SwiftUI, using `MenuBarExtra` (macOS 13 or later).
- IOKit power source APIs for battery level and charging state.
- `UserNotifications` for notifications.
- `@AppStorage` / `UserDefaults` for settings.
- Menu bar only, no Dock icon (Info.plist: Application is agent = YES).

## Out of scope for v1 (v2 and later)
- High-charge alert (warn at e.g. 80% while plugged in, to protect battery health).
- Launch at login.
- Escalating alerts (lower thresholds look and sound more urgent).
- Snooze or repeat until plugged in.
- Custom sounds.
- Support for older macOS versions.
- Design and UI polish pass.
- Public release (signing, notarization, distribution).

## Notes for the design pass later
While using v1 daily, keep a list of every time an alert annoyed me or I wished it behaved differently. That list becomes the v2 brief.

## Success criteria for v1
- Alerts fire at the levels I set, reliably, including after sleep.
- No repeated or spammy alerts.
- I would actually keep it running on my Mac after a week of use.
