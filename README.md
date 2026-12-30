# MyTimer

A small macOS timer and stopwatch. Up to 4 timers show at once as colored rows in an always-on-top floating window and as small colored pills in the menu bar. Click the menu bar timer icon (or any pill) to add and manage timers.

## Download

Prebuilt apps are on the [Releases page](https://github.com/AndrewHuffman/MyTimer/releases). Each one runs on Apple Silicon and Intel Macs, macOS 14 or later.

- **`vX.Y.Z` releases:** versioned builds.
- **`dev` pre-release:** the latest commit on `main`, replaced on every push.

Unzip it and move `MyTimer.app` to Applications. The app is ad-hoc signed, not notarized, so macOS blocks the downloaded copy at first. Clear the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/MyTimer.app
```

Or try to open it, then go to System Settings → Privacy & Security and click Open Anyway.

## Build and run

```sh
Scripts/build-app.sh        # produces build/MyTimer.app
open build/MyTimer.app
```

Or build and install to `/Applications`, replacing any copy there:

```sh
Scripts/install-app.sh
```

If MyTimer is running, it is quit first and the installed copy is opened afterwards; timers carry over. "Open at login" belongs to the copy that turned it on, so if you enabled it from `build/MyTimer.app`, turn it off and on again in the installed copy's Settings.

Requires Xcode (the script uses its toolchain without changing `xcode-select`). No dependencies. macOS 14 or later.

Optional environment variables for `build-app.sh` (CI sets all three):

| Variable | Effect |
|---|---|
| `UNIVERSAL=1` | One binary for arm64 and x86_64 (default: this Mac's architecture only) |
| `APP_VERSION=1.2.0` | `CFBundleShortVersionString` in the built app |
| `APP_BUILD=42` | `CFBundleVersion` in the built app |

The version variables change only the copy inside the bundle; `Resources/Info.plist` is left alone.

App icon: `Resources/AppIcon.icon` is the source, in Icon Composer's format (`icon.json` plus SVG layers), with light and dark versions; macOS 26 and later also derive tinted and clear ones. Open it in Icon Composer (inside Xcode) or edit the files. `Resources/Assets.car` and `Resources/AppIcon.icns` are compiled from it and committed, so builds and CI need nothing extra. After editing the icon:

```sh
Scripts/make-icon.sh        # needs Xcode 26 or later
```

Tests:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

## Releasing

`.github/workflows/release.yml` runs the tests and builds a universal app on a GitHub macOS runner:

- Every push to `main` replaces the `dev` pre-release.
- Pushing a version tag publishes a release named after it, with generated notes:

  ```sh
  git tag v1.2.0 && git push origin v1.2.0
  ```

Each release has `MyTimer-<version>.zip` (or `MyTimer-dev.zip`) and its `.sha256`. The workflow has a commented-out section for Developer ID signing and notarization, ready for when there is an Apple Developer account.

## Adding timers

Click the menu bar icon (or any pill), type, press Return.

| Input | Meaning |
|---|---|
| `3h`, `90m`, `45s`, `1h30m`, `1h30`, `1.5h`, `1d` | Duration |
| `25` | A bare number is minutes |
| `5 min`, `1 hour 30 min` | Spelled-out units |
| `4:32pm`, `4pm`, `4:32 PM` | Clock time, next occurrence |
| `16:32` | 24-hour clock time, next occurrence |
| `4:32` | No am/pm: whichever of 04:32 or 16:32 comes next |
| `3h tea`, `4:32pm standup`, `tea 3h` | The rest of the text is the name |
| `stopwatch`, `sw`, `sw run` | Stopwatch counting up from zero, with an optional name |

The stopwatch button next to the field also starts one, named after whatever is typed. So does New Stopwatch in the floating window's right-click menu.

Unnamed timers are called `Timer 1`, `Timer 2`, and so on (`Stopwatch 1` for stopwatches). Each new timer gets the first color not already in use.

## Using it

- **Floating window:** stays above every window, on every Space and over fullscreen apps. Drag it anywhere; it remembers its position and hides when there are no timers. Right-click a timer to pause, add time, restart, delete, start a new timer, or hide the window.
  - **Grid view:** every shown timer as a tile, two per row. Double-click a tile (or right-click, Show Only This Timer) to switch to single view on that timer.
  - **Rows view:** every shown timer as a compact one-line row (name left, time right), stacked. With one timer the window is a single row.
  - **Single row view:** one timer as a compact one-line row, with a grid button on its left to show all timers and an arrow to step to the next one.
  - **Single view:** one timer, large, with arrows to step through the others. Double-click it, or click the grid button, to go back to grid or rows, whichever you used last.
  - **Resize:** drag the grip in the bottom-right corner to scale the whole window (0.7x to 3x); the size is remembered. Right-click, Reset Size, returns to normal.
  - **Opacity:** the slider in Settings fades the whole window, from 100% down to 20%.
  - Switch views from the right-click menu (View) or in Settings.
- **Stopwatches:** sit alongside timers everywhere, marked with a stopwatch icon in the floating window. They can be paused, restarted from zero, renamed and recolored; they never finish or alert. They show `14:05` up to an hour, then `1h 05m`.
- **Finish alert:** when a timer ends, a window appears at the top center of the screen with Dismiss, +5 min and Restart. It does not take keyboard focus, so typing cannot dismiss it by accident.
- **Popover rows:** click the color dot to recolor, click the name to rename, then pause/resume, `+1`/`+5` minutes, restart, delete.
- **Menu bar:** with no timers it shows a stopwatch icon. The first timer takes the icon's place as a pill showing its time on its color, and newer timers line up to its left (oldest on the right, the same order as the floating window). Paused pills are dimmed with `❙❙`. When the last timer goes, the pill turns back into the icon.
- **Finish:** the sound plays once, the timer flashes, and the time counts up (`+2:15`). Dismiss it from the alert, the `x` on its floating row, or by clicking its menu bar pill.
- **More than 4 timers:** finished timers get a slot first, then running stopwatches, then the timers ending soonest, then paused ones. All of them are in the popover.
- **Settings** (gear icon): finish sound, and switches for the floating window (plus its view and opacity), the finish alert, the menu bar pills, and open at login.
- Timers are saved in `~/Library/Application Support/MyTimer/state.json` and survive quitting and reboots.

If the menu bar is full, macOS puts new items behind its "Show Hidden Menu Bar Items" (`«`) control. Hold Command and drag the icon (or the pill in its place) and the other pills to where you want them; macOS remembers the positions.

## Layout

```
Sources/MyTimerCore/     pure logic, unit tested
  TimerItem.swift          the model, countdown or stopwatch: absolute date, pause, extend, restart
  TimerInputParser.swift   shorthand -> end date + name, or a stopwatch
  TimeDisplay.swift        remaining or elapsed -> text, and how long that text stays valid
  TimerStore.swift         timer list, settings, menu bar selection, JSON persistence
  Palette.swift            the 8 colors
Sources/MyTimer/         the app
  DisplayCoordinator.swift     the refresh loop: snapshots for every surface, sound, next wake-up
  StatusBarController.swift    menu bar icon that turns into the first pill, the other pills, the quick-add popover
  FloatingPanelController.swift  the always-on-top timer window (grid and single views)
  FinishAlertController.swift  the window shown when a timer ends
  OverlayPanel.swift           the borderless always-on-top window both of those use
  TimerPillView.swift        draws one pill
  TickScheduler.swift        the single wake-up timer
  PopoverView.swift, TimerRowView.swift, SettingsView.swift
  AlertPlayer.swift          system sounds
Scripts/build-app.sh     release build + .app bundle + ad-hoc signing
Scripts/install-app.sh   build, then install to /Applications (quits and reopens a running copy)
Scripts/make-icon.sh     AppIcon.icon -> Assets.car + AppIcon.icns
Resources/Info.plist
Resources/AppIcon.icon/  the app icon source, light and dark (the .car and .icns are compiled from it)
.github/workflows/release.yml  CI: test, universal build, GitHub releases
```

## How it stays cheap

- Timers store an end date and stopwatches a start date; nothing is counted.
- One one-shot timer for the whole app, re-armed for the moment the display next changes. A pill showing `2h 14m` wakes the app once a minute; only the last hour (or a stopwatch's first) ticks every second. With nothing running there are no wake-ups.
- A pill is redrawn only when its content changes, and its text is laid out once per change.
- State is written on edits, never on ticks.

Measured on an M4 Max with several displays: about 0% CPU with only hour-scale or paused timers, and roughly 1.6% of one core for a timer ticking every second in both the floating window and the menu bar. Most of the menu bar share is macOS re-snapshotting the status item for each display; turning off "Timers in the menu bar" avoids it.
