# Battery Alert: v2a Spec (the Bat)

## Story
When it is time to charge, a pixel bat flies down and perches in the bottom right corner of the screen. It stays until you plug in. Each time the battery drops another percent, it shakes. When you plug in, it flies away. You can also shoo it away. The aim is to make plugging and unplugging fun instead of a nag.

## Scope
- **v2a (this doc):** personal build. Bat overlay, animation, sound, shoo, launch at login.
- **v2b (later):** public DMG release. See "Not in v2a".
- v1 behaviour (menu bar percentage, flexible threshold list, once per threshold per discharge) is kept. The bat replaces v1's popup window and system notification.

## Decisions made
| Topic | Decision |
|---|---|
| Alert style | Bat plus sound only. **No system notifications** (no top right banners). v1 popup window is removed. |
| Shoo | Click the bat to shoo it away. Everywhere else the screen is click-through. |
| Plug in | Bat takes off and flies away. |
| Launch at login | Yes, with a toggle in the panel. |
| Sprites | Generated from the supplied pixel image (done, see Assets). |
| Public DMG | Later. Not paying for the Apple Developer Program. |

## Bat behaviour (state machine)
| State | Trigger | What happens |
|---|---|---|
| Away | Default, or plugged in, or shooed | No bat on screen. |
| Flying in | Unplugged and level drops to or below a threshold | Bat flaps along a curved path from off screen into the bottom right corner. Chirp sound plays on arrival. |
| Landing | Reaches the corner | 3 frame wing fold, then perches. |
| Perched idle | After landing | Idle loop: slow blink every few seconds, occasional ear twitch. Stays until plugged in or shooed. |
| Reacting | Battery drops another 1% while perched | Short shake animation, then back to idle. Applies at every level. |
| Taking off | Plugged in, or clicked | Reverse of landing, then flaps off screen. |
| Shooed | User clicked the bat | Bat flies away. Returns after the shoo duration (default 10 min) if still unplugged and below a threshold. |

Rules carried over from v1:
- Each threshold triggers its arrival once per discharge. If several thresholds are crossed at once (for example after sleep), the bat arrives once.
- Plugging in resets everything.

## Overlay window
- Small borderless transparent window, just big enough for the bat, anchored to the bottom right of the **main display's** visible area. Using the visible frame keeps it above the Dock and out of the way if the Dock is on the right edge.
- Always on top, joins all Spaces, shows over full screen apps.
- Pixel perfect: sprites are scaled up with nearest neighbour (no smoothing). Default scale is 4x, so a 40x24 sprite is 160x96 points.
- Clicks pass through everywhere except on the bat's own pixels. Clicking the bat triggers the shoo.
- Not a Dock icon. Menu bar app only.

## Menu bar panel
- Current percentage and charging state.
- Threshold list (add and remove, 1 to 99%, default 20, 10, 3).
- Shoo duration (default 10 minutes).
- Sound on or off.
- Launch at login on or off.
- **Test bat** button (plays the full fly in, perch, shake, takeoff cycle).
- **Shoo bat** button.
- Quit.

## 80% unplug nudge (assumption, please confirm)
You said the bat does not need a special reaction at 80%. I have kept the feature with no new animation: while plugged in, when the level reaches an "unplug at" value (default 80%, user-settable), the bat flies in and perches exactly like the low battery bat. It flies away when you unplug. If you would rather drop the 80% nudge from v2a entirely, delete this section.

## Sound
- One short 8-bit chirp on arrival. Optional, on by default, toggle in the panel.
- No sound on shake in v2a.

## Launch at login
Use `SMAppService.mainApp` (macOS 13 or later). The toggle in the panel registers or unregisters it.

## Assets (generated)
Located in `Assets/`:
- `frames/*.png`: 14 frames, each 40x24 px, transparent background, black bat with a 1 px white outline so it is visible on dark and light wallpapers.
- `bat_spritesheet.png` and `bat_spritesheet.txt`: all frames in one strip with the frame order.
- `bat_preview.gif`: full preview of the story (fly in, land, idle, shake, take off).

Frame sets:
| Set | Frames | Used for |
|---|---|---|
| fly_0 to fly_3 | 4 | Flap loop: wings up, flat, down, flat. Used for flying in and flying away. |
| land_0 to land_2 | 3 | Wings folding in. Played in reverse for take off. |
| idle_0 to idle_2 | 3 | Perched: normal, blink, ear twitch. |
| shake_0 to shake_3 | 4 | Perched, jittering left and right. |

Timing (starting values, tune by eye): flap 10 fps, landing 100 ms per frame, idle blink every 3 to 4 seconds, ear twitch every 8 seconds or so, shake 60 ms per frame.

Known limits: the flying frames are derived from the supplied image, so they are rough. The perched pose is hand drawn by me, because the source image only has the wings spread pose. Both can be redrawn later in a pixel editor without changing the code, as long as the file names and the 40x24 size stay the same.

## Build order
1. Overlay window showing one static bat in the corner, click-through except on the bat.
2. Sprite animator that plays named frame sets at a frame rate.
3. State machine wired to the v1 battery monitor (arrive, perch, shake, depart).
4. Fly in and fly away motion paths.
5. Shoo, with the return timer.
6. Sound.
7. Launch at login and panel settings.
8. Test pass (see below).

## Success criteria
- The bat arrives at the right levels, once per threshold, and still arrives after sleep.
- Plugging in always makes it leave, and unplugging above the thresholds never summons it.
- The shake fires on each 1% drop and not more often.
- Clicks everywhere else on screen still reach the apps underneath.
- It works with a full screen app and with the Dock on the bottom and on the right.
- It is still running and not annoying after a week of daily use.

## Not decided yet
- **Reduce Motion:** respect the macOS accessibility setting by skipping the flight and just fading the bat in. Small to add, so probably worth doing.
- **Quiet mode** for presentations and screen sharing.
- **Multiple monitors:** v2a uses the main display only.
- **Mood by level:** calmer at 10%, more restless at 3%. Nice to have, not in the first cut.

## Not in v2a (v2b and later)
- Public DMG release. Without paid Apple signing and notarization, other people see an "unidentified developer" warning, and on recent macOS versions opening the app needs a trip through System Settings, Privacy and Security. Fine for friends, rough for strangers. Revisit when you decide to share it.
- Custom skins or sounds, stats, and other pets.
