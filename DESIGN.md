# PlainScreenSaver design notes

Background, rationale, measurements and the decision log. `AGENTS.md` holds the rules an agent needs in every session; this file is read when a decision or a number needs its reasons.

Raw measurement data (logs, CSVs, test scripts) lives in `docs/` on the author's machine only; it is not in the repository.

## Why an app extension

The author used ArtSaver, a legacy `.saver`. After unlocking, `legacyScreenSaver` kept about 1 GB. Since Sonoma, legacy screen saver views are never released and pile up, so `legacyScreenSaver` (Wallpaper) keeps MB to GB of memory after the saver stops.

- https://lists.apple.com/archives/cocoa-dev/2024/Sep/msg00001.html
- https://developer.apple.com/forums/thread/787444 (FB19204084 and others)

PlainScreenSaver therefore uses the screen saver app extension (`.appex`) that Apple's own screen savers use and Aerial 4 moved to. The extension point is private API and may break in any macOS update; that risk is accepted for a personal tool.

- https://github.com/AerialScreensaver/Aerial
- https://github.com/AerialScreensaver/AppexSaverMinimal (README, BACKGROUND.md); the project started from this template (MIT, see `LICENSE-AppexSaverMinimal`)
- https://aerialscreensaver.github.io/developers/appex-lifecycle/

Measured in phase 1 (3 runs of ArtSaver, 9 of the template): `legacyScreenSaver` grew by about 240 MB per start and unlock and stayed after unlock; the extension process exited after unlock.

### Rejected

- Legacy saver calling `exit(0)` on stop: on Tahoe macOS may stop launching third-party savers and leave a black screen until reboot (Aerial developer, forum thread above; also https://wadetregaskis.com/how-to-make-a-macos-screen-saver/).
- Legacy saver that stops old instances and leaves them: fallback only, not needed.
- A full-screen app: ordinary windows cannot sit above the lock screen, so it cannot work with the OS screen lock, and idle detection would need a resident process.

## Extension Info.plist

From the template's BACKGROUND.md:

- `CFBundlePackageType = XPC!`
- In `NSExtension`: `NSExtensionPointIdentifier = com.apple.screensaver`, `NSExtensionPointVersion = 1.0`, `NSExtensionPrincipalClass = $(PRODUCT_MODULE_NAME).PlainScreenSaverExtension`
- At the root: `NSExtensionContextClass = ScreenSaverExtensionContext` (Aerial crashed on macOS 14/15 without it), `ScreenSaverViewControllerClass`, `SSENeedsAnimationTimer = false`, `SSEHasConfigureSheet = false`

## Lifecycle on macOS 26.7.3 (measured)

- Views are created at 0x0 with `isPreview: false`; the host sizes them a few milliseconds later. `startAnimation()` arrives several times per view.
- `stopAnimation()` and a nil-window `viewDidMoveToWindow()` were never observed. Usually the process exits within seconds of unlock. In 3 of 10 automated runs it stayed, with its views still attached and holding the image (18 MB) for over three minutes, until the next start. `com.apple.screensaver.didstop` still arrives, so the slide show detaches all views on it; a lingering process then holds 12 MB. Such a process was also seen being reused for the next start.
- Opening System Settings starts two extension processes whose views stay 0x0; they exit when System Settings closes.
- Every display change makes the host recreate the extension process.
- All extension processes have PPID 1. Tell instances apart by lifetime (System Settings open versus `ScreenSaverEngine` running), the manager's `isPreview`, and view size.
- macOS 27.2 (template measurements) reuses the process across sessions, which is why the release paths stay even though macOS 26 mostly exits.

## Display and decoding

- One dedicated sublayer per view with `contentsGravity = .resizeAspectFill` and `masksToBounds = true`; implicit animations off when swapping.
- Layer contents are a BGRA `IOSurface` tagged with the image's colour space (`kIOSurfaceColorSpace`). Core Animation keeps its own copy of a `CGImage` set as contents; with a surface the footprint for a 1536x1024 image fell from 24 MB to 18 MB.
- ImageIO `CGImageSourceCreateThumbnailAtIndex` with `FromImageAlways`, `WithTransform`, `ShouldCacheImmediately` and `ThumbnailMaxPixelSize`. The size is the smallest long side that covers every screen with aspect fill, computed on the EXIF-oriented size, capped at the original. Decoded once per image and shared by all views; no crop, because screens with different aspect ratios share it.
- Cost: about 80 ms CPU per decode for 1536x1024; a 60 s interval averages about 0.1% of one core.
- Baseline footprint without an image is about 12 MB. About 6.4 MB of it is ColorSync transform tables (352 KB x 18 for three displays) held by AppKit and CoreUI caches; they appear for any window, with or without our content, and cannot be removed from our code. CoreGraphics also keeps decoded pixels in its image cache, but as purgeable (volatile) memory that does not count.

## Registration and the screen saver choice

- Xcode registers every macOS app it builds with LaunchServices (`lsregister -f -R -trusted`, swift-build `ProductPostprocessingTaskProducer.swift`, `addAppProductRegistrationTasks`), and that registers the embedded extension. No build setting turns this off, so `scripts/install.sh` builds Release with the install action straight into `~/Applications`, and Debug checks build only the extension scheme.
- The choice is stored in `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` as the extension's file path. Reproduced: when the chosen copy is unregistered while another copy with the same bundle ID is registered, a `WallpaperAgent` restart resets the choice to the default. Without a second copy the choice survives unregistering, reinstalling, sleep and `WallpaperAgent` restarts.
- System Settings lists screen savers from the `WallpaperAgent` view-model cache (`$(getconf DARWIN_USER_CACHE_DIR)com.apple.wallpaper.agent/com.apple.wallpaper.view-model-cache/extension-com.apple.wallpaper.extension.legacy-screenSaver`) with thumbnails under `com.apple.wallpaper.extension.legacy/com.apple.wallpaper.legacy.thumbnails/`. A new thumbnail shows only after those entries are deleted and `WallpaperAgent` restarts.

## Test results (phases 1 to 4, 2026-12-04)

- Image cases: EXIF rotation, portrait, panorama, 12000x8000 (decoded at 4096x2731), corrupt file (black), empty folder (black), invalid `config.json` (defaults), hidden and non-image files (ignored), HEIC: all as specified.
- Ten automated start and stop cycles, password unlock, sleep and wake, display hotplug: no problems. Extension footprint while showing 18 MB, stable; CPU about 0% between image switches.
- Not yet checked: the choice surviving a reboot.

## Decision log

- 2026-12-03: App extension instead of a legacy `.saver`. Reason: see "Why an app extension".
- 2026-12-03: No options UI; settings come from `config.json`. `sequential` does not remember its position. Load failures show black.
- 2026-12-04: Continue with the app extension after phase 1 showed no memory left after unlock.
- 2026-12-04: Decode once at the largest size any screen needs and share it; no aspect crop, because screens with different aspect ratios are attached.
- 2026-12-04: Register only the Release build in `~/Applications`; no automatic registration of Debug builds. The template's register build phase was removed for `scripts/install.sh`, because Xcode registers built apps anyway.
- 2026-12-04: Project made by copying and renaming AppexSaverMinimal (signing, build settings and Info.plist were already verified); PaperSaver, the options sheet and the rainbow animation removed.
- 2026-12-04: Product name PlainSaver (`com.shuheykoyama.PlainSaver`), image folder `~/Pictures/PlainSaver`, path built from the `getpwuid` home because the pictures directory API returns the sandbox container.
- 2026-12-04: An invalid `config.json` (not JSON, unknown mode, negative or non-numeric interval) falls back to the defaults and logs an error; a missing key takes its default. One image means no timer. The spec did not cover these; reported to the author.
- 2026-12-04: Layer contents are IOSurfaces, not CGImages, to avoid Core Animation's copy.
- 2026-12-04: `com.apple.screensaver.didstop` is a primary release trigger, not only a fallback, because macOS 26 can leave the process alive with nothing else telling the views.
- 2026-12-04: `install.sh` refuses to run while another copy of the extension is registered, after reproducing the choice reset.
- 2026-12-04: The 6.4 MB of AppKit and CoreUI colour transform tables is left alone; it is outside our code.
- 2026-12-04: Measurement data stays out of the public repository.
- 2026-12-04: Renamed PlainSaver to PlainScreenSaver (`com.shuheykoyama.PlainScreenSaver`, image folder `~/Pictures/PlainScreenSaver`, repository `PlainScreenSaver`). "ScreenSaver" follows Apple's API names (`ScreenSaver.framework`, `ScreenSaverView`) and the "Screen Saver" label in System Settings. The repository is named after the product, as most macOS app and screen saver repositories on GitHub are.
