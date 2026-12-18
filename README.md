# MyTimer

A small macOS timer. Up to 4 timers show at once as colored rows in an always-on-top floating window and as pills in the menu bar. Click the menu bar timer icon to add and manage timers.

## Build and run

```sh
Scripts/build-app.sh        # produces build/MyTimer.app
open build/MyTimer.app
```

Requires Xcode (the script uses its toolchain without changing `xcode-select`). No dependencies. macOS 14 or later.

Tests:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

## Adding timers

Click the menu bar icon, type, press Return.

| Input | Meaning |
|---|---|
| `3h`, `90m`, `45s`, `1h30m`, `1h30`, `1.5h`, `1d` | Duration |
| `25` | A bare number is minutes |
| `5 min`, `1 hour 30 min` | Spelled-out units |
| `4:32pm`, `4pm`, `4:32 PM` | Clock time, next occurrence |
| `16:32` | 24-hour clock time, next occurrence |
| `4:32` | No am/pm: whichever of 04:32 or 16:32 comes next |
| `3h tea`, `4:32pm standup`, `tea 3h` | The rest of the text is the name |

Unnamed timers are called `Timer 1`, `Timer 2`, and so on. Each new timer gets the first color not already in use.

## Using it

- **Floating window:** stays above every window, on every Space and over fullscreen apps. Drag it anywhere; it remembers its position and hides when there are no timers. Right-click a timer to pause, add time, restart, delete, start a new timer, or hide the window.
  - **Grid view:** every shown timer as a tile, two per row. Double-click a tile (or right-click, Show Only This Timer) to switch to single view on that timer.
  - **Rows view:** every shown timer as a compact one-line row (name left, time right), stacked. With one timer the window is a single row.
  - **Single row view:** one timer as a compact one-line row, with a grid button on its left to show all timers and an arrow to step to the next one.
  - **Single view:** one timer, large, with arrows to step through the others. Double-click it, or click the grid button, to go back to grid or rows, whichever you used last.
  - **Resize:** drag the grip in the bottom-right corner to scale the whole window (0.7x to 3x); the size is remembered. Right-click, Reset Size, returns to normal.
  - Switch views from the right-click menu (View) or in Settings.
- **Finish alert:** when a timer ends, a window appears at the top center of the screen with Dismiss, +5 min and Restart. It does not take keyboard focus, so typing cannot dismiss it by accident.
- **Popover rows:** click the color dot to recolor, click the name to rename, then pause/resume, `+1`/`+5` minutes, restart, delete.
- **Finish:** the sound plays once, the timer flashes, and the time counts up (`+2:15`). Dismiss it from the alert, the `x` on its floating row, or by clicking its menu bar pill.
- **More than 4 timers:** finished timers get a slot first, then the ones ending soonest, then paused ones. All of them are in the popover.
- **Settings** (gear icon): finish sound, and switches for the floating window, the finish alert, the menu bar pills and their names, and open at login.
- Timers are saved in `~/Library/Application Support/MyTimer/state.json` and survive quitting and reboots.

If the menu bar is full, macOS puts new items behind its "Show Hidden Menu Bar Items" (`«`) control. Hold Command and drag the pills and icon to where you want them; macOS remembers the positions.

## Layout

```
Sources/MyTimerCore/     pure logic, unit tested
  TimerItem.swift          the model: absolute end date, pause, extend, restart
  TimerInputParser.swift   shorthand -> end date + name
  TimeDisplay.swift        remaining -> text, and how long that text stays valid
  TimerStore.swift         timer list, settings, menu bar selection, JSON persistence
  Palette.swift            the 8 colors
Sources/MyTimer/         the app
  DisplayCoordinator.swift     the refresh loop: snapshots for every surface, sound, next wake-up
  StatusBarController.swift    menu bar pills and the quick-add popover
  FloatingPanelController.swift  the always-on-top timer window (grid and single views)
  FinishAlertController.swift  the window shown when a timer ends
  OverlayPanel.swift           the borderless always-on-top window both of those use
  TimerPillView.swift        draws one pill
  TickScheduler.swift        the single wake-up timer
  PopoverView.swift, TimerRowView.swift, SettingsView.swift
  AlertPlayer.swift          system sounds
Scripts/build-app.sh     release build + .app bundle + ad-hoc signing
Resources/Info.plist
```

## How it stays cheap

- Timers store an end date; nothing is decremented.
- One one-shot timer for the whole app, re-armed for the moment the display next changes. A pill showing `2h 14m` wakes the app once a minute; only the last hour ticks every second. With nothing running there are no wake-ups.
- A pill is redrawn only when its content changes, and its text is laid out once per change.
- State is written on edits, never on ticks.

Measured on an M4 Max with several displays: about 0% CPU with only hour-scale or paused timers, and roughly 1.6% of one core for a timer ticking every second in both the floating window and the menu bar. Most of the menu bar share is macOS re-snapshotting the status item for each display; turning off "Timers in the menu bar" avoids it.
