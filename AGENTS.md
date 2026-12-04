# PlainScreenSaver

A macOS screen saver that shows images from `~/Pictures/PlainScreenSaver` and nothing else. It is a screen saver app extension (`.appex`) on Apple's private `com.apple.screensaver` extension point, not a legacy `.saver`, because legacy savers leak memory after unlock. For the author's own Mac only: 16-inch MacBook Pro 2019 (Intel), macOS 26 (Tahoe), three displays. Not distributed. Background, measurements and the decision log are in `DESIGN.md`.

## Working rules

- Talk to the author in Japanese. Write code, comments, commit messages and repository docs in English.
- Performance comes first: minimal memory and CPU while showing and after unlock. Back claims with measurements (`footprint`, `ps`, `heap`), not guesses.
- Check facts against primary sources (Apple docs, SDK headers, system bundle Info.plists, measurements on this Mac) and cite them. Label anything unverified.
- Ask the author before changing the spec, running `pluginkit -r`, changing system settings, or deleting files outside the repository.
- Only the author can select the screen saver in System Settings, unlock, or type the password. Give them exact steps and what to watch for.
- Add a dated entry to the decision log in `DESIGN.md` when the implementation departs from the spec or a design choice changes.

## Commands

- Unit tests (pure logic in `PlainScreenSaverExtension/Core`): `swift test`
- Compile check: `xcodebuild -project PlainScreenSaver.xcodeproj -scheme PlainScreenSaverExtension -configuration Debug -derivedDataPath build build`
- Never build the `PlainScreenSaver` app scheme in Debug: Xcode registers every app it builds, which makes a second registered copy of the extension.
- Install and register: `scripts/install.sh`, then `killall WallpaperAgent`. The script stops if another copy is registered or no signing team is set.
- Signing team and bundle ID prefix live in the untracked `Local.xcconfig` (see `Config.xcconfig`); never write them into the project file or the code.
- Redraw the thumbnail: `swift scripts/thumbnail.swift`
- Logs: `/usr/bin/log stream --info --predicate 'subsystem ENDSWITH ".PlainScreenSaver"'` (category `SlideShow` for sessions and images)
- After moving or renaming the repository folder, run `swift package reset` once; the SwiftPM cache keeps absolute paths.
- Memory of the running saver: `footprint $(pgrep -x PlainScreenSaverExtension)`
- Unattended start and stop, only with the screen lock turned off by the author for the test: `open -a ScreenSaverEngine`, then `osascript -e 'tell application "System Events" to stop current screen saver'`. Never `killall ScreenSaverEngine`: loginwindow keeps thinking the saver runs and refuses the next start.

## Requirements

- Show the image with aspect fill, centred, no black bars. No effects: no transitions, zoom or overlays.
- Run as a normal macOS screen saver, so "require password after screen saver" works; chosen in System Settings > Wallpaper > Screen Saver.
- Same image on every display.
- Images: every file ImageIO can read in `~/Pictures/PlainScreenSaver`, skipping hidden and non-image files. The folder is read once per start.
- `config.json` in the same folder: `{"mode": "random" | "sequential", "interval": seconds}`. Missing file: `random`, `0`.
  - `random`: a random image per start; with `interval > 0`, a new random image each interval, never the previous one.
  - `sequential`: start at the first image in Finder order (`localizedStandardCompare`) and advance each interval; no saved position.
- Anything that fails to load shows black. No options UI.

## Gotchas (measured on macOS 26.7.3)

- Views arrive at 0x0 with `isPreview: false`. Start only once the view has a window and a non-zero size; `startAnimation()` comes several times, so starting must be idempotent. System Settings keeps 0x0 instances: never decode for them.
- `stopAnimation()` and a nil window rarely or never arrive. The process may exit, or linger and later be reused. Release everything on `com.apple.screensaver.didstop`, and keep the window and `stopAnimation()` paths too. Never call `exit(0)`.
- Set layer contents to an `IOSurface`, not a `CGImage`; Core Animation copies a `CGImage`.
- Decode once at the largest size any screen needs (never above the original) and share it across views.
- Build the image folder path from `getpwuid(getuid())`; `NSHomeDirectory()` and the pictures directory API point into the sandbox container.
- Keep exactly one registered copy, in `~/Applications`. The choice is stored as the extension's file path and resets to the default if `WallpaperAgent` restarts while the chosen copy is unregistered and another copy exists.
- System Settings caches the list and thumbnails; see `DESIGN.md` for the cache files to clear.
- About 6.4 MB of the 12 MB baseline is AppKit colour transform tables, outside our control.
