# Battery Bat: v2a Design Handoff

Companion to `SPEC_v2a.md`. This doc covers the new UI: the menu bar popover, the App Settings window and the About window. Where this doc and the spec disagree about the UI, this doc wins. Bat behaviour (state machine, overlay window, sprites, timings) is unchanged from the spec.

Source of truth for visuals: Paper file **BatteryApp** (7 artboards: Popover / On battery, Popover / Charging, Popover / Low battery, Settings / Alerts, Settings / Bat, Settings / General, About).

---

## 1. What changed from the spec

| Area | Before (v1 / spec panel) | Now |
|---|---|---|
| Popover content | Percentage, threshold editor, nudge, shoo duration, sound, launch at login, Test Bat, Shoo Bat, Quit | Percentage, **time left**, gauge, bat, 4 menu rows only |
| Threshold list | Editable in the popover | Moved to **Settings > Alerts** |
| Unplug nudge, shoo duration | Popover | **Settings > Alerts** |
| Chirp sound | Popover checkbox | **Settings > Bat** |
| Test Bat button | Popover | **Settings > Bat** ("Test flight") |
| Shoo Bat button | Popover | **Removed.** Clicking the bat on screen is the only way to shoo. |
| Launch at login | Popover checkbox | **Settings > General** |
| Mac battery settings | Not present | New popover row, opens the macOS Battery pane |
| About | Not present | New popover row, opens a small About window |
| Look | Native macOS grey | Custom dark theme (section 2) |

New settings that did not exist before: **Bat size** (3x / 4x / 5x, default 4x), **Fade in instead of flying** (Reduce Motion), **Menu bar shows** (Icon / Icon + %).

---

## 2. Theme

Mood: a car's instrument cluster at night. Dark surfaces, one amber accent, red only for low battery. Always dark, regardless of system appearance.

### Colours

| Token | Hex | Use |
|---|---|---|
| `bg` | `#0D0C0A` | Window and popover background |
| `panel` | `#1A1814` | Raised surfaces: menu area, chips, steppers, empty gauge segments, title bar |
| `line` | `#2E2A23` | 1 px borders and dividers |
| `text` | `#F3EBDD` | Primary text, big percentage |
| `muted` | `#9A9182` | Secondary text, labels, shortcuts |
| `primary` | `#FFB020` | Amber accent: gauge fill, % sign, active tab underline, toggles on, primary button, links |
| `warning` | `#FF4A2B` | Low battery only: LED, percentage, gauge fill |
| (selected) | `#26231D` | Highlighted menu row |
| (control) | `#3A352D` | Selected segment, toggle off track, traffic lights |
| (subtle) | `#4A443A` | Dashed borders, flight path, closed eyes |

### Type

Bundle both fonts in the app (both are free on Google Fonts, OFL licence). Register them via `ATSApplicationFontsPath` in Info.plist or `CTFontManagerRegisterFontsForURL`.

| Role | Font | Size / weight | Notes |
|---|---|---|---|
| Big percentage | Silkscreen Bold | 76 pt, line height 72, tracking -0.04 em | Text colour |
| % sign | Space Grotesk SemiBold | 30 pt | Amber (red when low). Do not use Silkscreen here, its % glyph looks broken. |
| Small caps labels | Silkscreen Regular | 10 to 12 pt, tracking 0.12 em, uppercase | Status line, tab names, gauge E / F |
| Row titles | Space Grotesk Medium | 14 to 15 pt | |
| Descriptions | Space Grotesk Regular | 13 pt, line height 18 | Muted |
| Values in controls | Silkscreen Regular | 13 to 14 pt | e.g. `80%`, `10 MIN`, `20%` |

### Shape

- Popover and windows: corner radius 14, 1 px `line` border.
- Rows, chips, buttons, steppers: radius 6.
- Toggles: 38 x 22 pill, 16 px knob. On = amber track, `bg` knob, knob right. Off = `#3A352D` track, `muted` knob, knob left.
- No shadows except the status LED glow (`0 0 8px` in the LED colour).

---

## 3. Menu bar popover

Width 320 pt, height fits content. Two zones: **Hero** (bg) and **Menu** (panel, 1 px `line` on top).

### Hero (padding 18 top, 20 sides, 22 bottom)

1. **Status line** (Silkscreen 11, muted, tracking 0.12 em)
   - Left: 6 x 6 square LED + state text.
   - Right: bat status text.
2. **Readout** (22 pt below status)
   - Big percentage number + % sign on a shared baseline, 4 pt gap.
   - Time line 6 pt below: value in `text`, qualifier in `muted`, Space Grotesk 15.
3. **Gauge** (bat sits on top of it)
   - 20 segments, 3 pt gap, 280 pt wide, 14 pt tall, square corners. Each segment is 5%. Filled = `round(level / 5)`.
   - Filled segments in amber (red when low), empty segments in `panel`.
   - Below the bar (8 pt gap): `E` at left, `F` at right, Silkscreen 10 muted.
   - **Visit marker**: the number of the next threshold (e.g. `20`) in amber Silkscreen 10, placed under the bar at that threshold's x position.
   - **Bat**: the idle sprite at 4x (44 x 56 pt), standing with its feet on the top edge of the bar, horizontally centred on the visit marker. Leave 60 pt above the bar for it.

### The three states

| | On battery | Charging | Low battery (bat is out) |
|---|---|---|---|
| LED colour | Amber | Amber | Red |
| Status left | `ON BATTERY` | `CHARGING` | `LOW BATTERY` |
| Status right | `BAT VISITS AT 20%` (next threshold) | `BAT ASLEEP` | `BAT IS OUT` |
| Percentage colour | Text, % in amber | Text, % in amber | Number and % in red |
| Time line | `3h 12m left` + muted ` at this pace` | `38m` + muted ` to full` | `24m left` + muted ` · plug in soon` |
| Gauge fill | Amber | Amber, plus the next empty segment at 40% amber, pulsing slowly (about 1.5 s) | Red |
| Bat position | On the next threshold marker | On the next threshold marker | At the left (E) end. Hide `E` and show the next threshold (e.g. `3`) in red there. |
| Bat pose | Idle, eyes open | Eyes closed (eye pixels black), small muted `zZ` to the upper right | Idle, eyes open |

"Low battery" means the overlay bat is currently out (perched or shooed but below a threshold). If no thresholds remain below the current level, the status right reads `BAT STAYS HOME` and the marker is hidden.

**Time left edge cases** (use `IOPSGetTimeRemainingEstimate` / IOPowerSources):
- Estimate not ready yet (first minute after plug change): `Calculating…`
- Charging and full: `Fully charged`
- On adapter but not charging (e.g. optimised charging hold): `Plugged in, not charging`

### Menu (padding 6, rows 36 pt tall, 14 pt side padding, radius 6)

| Row | Right side | Action |
|---|---|---|
| App Settings | `⌘ ,` muted | Opens the Settings window (Alerts tab) |
| Mac Battery Settings | Small up-right arrow icon, muted | Opens `x-apple.systempreferences:com.apple.Battery-Settings.extension` |
| *(divider: 1 px `line`, inset 14, 5 pt above and below)* | | |
| About | | Opens the About window |
| Quit | `⌘ Q` muted | Quits the app |

Hover / keyboard selection: row background `#26231D`.

---

## 4. App Settings window

Width 560 pt, height fits content. Not resizable. Window background `bg`.

**Title bar** (panel background, 1 px `line` bottom border): traffic lights, centred title `Bat Settings` (Space Grotesk Medium 13, muted). Tabs sit inside the title bar area, 18 pt below the lights, 28 pt apart, left aligned at 18 pt.

**Tabs**: `ALERTS`, `BAT`, `GENERAL` in Silkscreen 12, tracking 0.12 em. Active tab: `text` colour with a 2 pt amber underline (12 pt below the label). Inactive: `muted`, no underline.

**Content**: 28 pt padding (32 bottom). Setting rows are 16 pt top and bottom padding, separated by 1 px `line`. No line after the last row. Each row: title (Space Grotesk Medium 15) with a muted description (13) 3 pt below on the left, control on the right. Controls in the same tab share a right edge.

### Alerts tab

1. **Bat arrives at**
   - Title + description: `Once per level, each time you unplug. Plugging in sends it home.`
   - Chips row (8 pt gap): one chip per threshold, sorted high to low. Chip = 34 pt tall, panel fill, `line` border, value in Silkscreen 14, muted `×` to remove. The lowest threshold's value is shown in red.
   - Last chip: `+ Add level` in amber Space Grotesk Medium 13, dashed `#4A443A` border. Clicking it turns into an inline number field (1 to 99). Reject duplicates.
2. **Unplug nudge**: `Bat shows up once you're charged this far`. Controls: toggle on the left, stepper on the right (`80%`, step 5, range 50 to 100). Stepper is disabled (50% opacity) when the toggle is off.
3. **Shoo for**: `Click the bat to shoo it. It returns after this long`. Stepper: `10 MIN` (options 5, 10, 15, 30, 60).

Stepper: 30 pt tall, panel fill, `line` border, `−` and `+` in muted Space Grotesk 15 (28 pt wide each), value in Silkscreen 13 in a 64 pt centre slot.

### Bat tab

1. **Preview stage** (150 pt tall, panel fill, `line` border, radius 10)
   - Bottom left: `PREVIEW` (Silkscreen 11 muted) above `Fly in, perch, shake, fly off` (Space Grotesk SemiBold 15).
   - Bottom right: **TEST FLIGHT** button (amber fill, `bg` text, Silkscreen 12, 34 pt tall, radius 6). Plays the full cycle on the real overlay, same as the spec's Test bat.
   - Top right: idle bat sprite (about 5x) with a dashed `#4A443A` curved flight path coming in from the left. Decorative.
2. **Chirp on arrival**: `A short 8-bit squeak when the bat lands`. Toggle, default on.
3. **Bat size**: `How big it looks in the corner of your screen`. Segmented control `3X / 4X / 5X`, default 4X. Maps to the sprite scale in the spec.
4. **Fade in instead of flying**: `Follows Reduce Motion in macOS by default`. Toggle. Default follows `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`; once the user flips it, store the explicit choice.

Segmented control: panel fill, `line` border, 2 pt inner padding, segments 40 x 26 (radius 4). Selected segment `#3A352D` with `text` label, others muted.

### General tab

1. **Launch at login**: `So the bat is always on watch`. Toggle, uses `SMAppService.mainApp` as in the spec.
2. **Menu bar shows**: `What sits next to your clock`. Segmented: `Icon` / `Icon + 51%` (live percentage in the label). Default `Icon + %`.

---

## 5. About window

Width 300 pt, height fits content, padding 36 top, 28 sides and bottom, everything centred.

- Idle bat sprite at 6x (66 x 84 pt).
- 24 pt below: `BATTERY BAT` in Silkscreen Bold 22. *(Placeholder name, confirm before shipping.)*
- `V2A · PERSONAL BUILD` in amber Silkscreen 10, tracking 0.14 em. Pull the version from the bundle.
- `A small bat that turns "plug me in" into a visit.` Space Grotesk 14, muted, two lines.
- 24 pt below: 1 px `line` divider, then `Made by Hari` (Space Grotesk 13, muted).

---

## 6. The bat in the UI

- The UI uses the same sprite files as the overlay (`Assets/frames/idle_0.png` etc.). Crop to the bat's bounding box: x 14 to 24, y 9 to 22 of the 40 x 24 frame (11 x 14 px). Always scale with nearest neighbour, never smooth.
- Load the sprite from one place so it can be swapped later. The final art is not decided yet.
- Sleeping (charging) pose: idle_0 with the two eye pixels at frame coordinates (17, 13) and (21, 13) turned black. Ship it as `sleep_0.png`, or recolour at runtime.
- On the dark popover the black body blends into the background, so the bat reads mostly as its white outline. This is accepted for now.
- **Asset bug:** `idle_1.png` (blink) is pixel-identical to `idle_0.png`, so the blink never shows. Fix: in idle_1, turn the eye pixels at (17, 13) and (21, 13) black.

---

## 7. Open questions

- Final app name (About window).
- Whether the bat body should get a lighter fill inside the popover only, so it looks solid on the dark background.
- Quiet mode (spec "Not decided yet") has no home yet. If added, it belongs in Settings > General.
