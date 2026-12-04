<h1 align="center">PlainScreenSaver</h1>

<p align="center">
  <a href="#requirements"><img src="https://img.shields.io/badge/platform-macOS%2026%2B-lightgrey?logo=apple" alt="Platform: macOS 26+"></a>
  <a href="https://www.swift.org"><img src="https://img.shields.io/badge/Swift-5-F05138?logo=swift&amp;logoColor=white" alt="Swift 5"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/shuheykoyama/PlainScreenSaver" alt="License: MIT"></a>
</p>

<p align="center">A macOS screen saver that fills every display with your own images, and does nothing else.</p>

<p align="center">
  <img src=".github/thumbnail.png" width="428" alt="PlainScreenSaver thumbnail: a campfire on a forest riverbank, framed by corner crop marks">
</p>

## Why

I wanted my own pictures as my screen saver. With the built-in options, any picture whose aspect ratio differs from the display was shown with black bars. The third-party ArtSaver filled the screen, but like every legacy `.saver` it runs inside macOS's `legacyScreenSaver` process, which since macOS Sonoma keeps screen saver views alive after you unlock. On my Mac that process held about 1 GB long after I was back at work, and grew by about 240 MB with every start. That is a macOS problem, not ArtSaver's.

PlainScreenSaver does one thing: it scales your image to cover each display, cropping the edges instead of adding bars, with no transitions, zoom or clock. It is built on the app-extension API that Apple's own screen savers use, so the memory is freed when you unlock.

## How it works

- A screen saver app extension (`.appex`) inside a small host app. macOS runs it in its own process for `WallpaperAgent`, not inside `legacyScreenSaver`.
- Each image is decoded once, at the smallest size that covers the largest display, and shared by all displays.
- The image is handed to Core Animation as an `IOSurface`, so no second copy is kept. While showing, the extension uses about 18 MB and almost no CPU; after unlock its process exits or drops the image.

[`DESIGN.md`](DESIGN.md) has the details: the lifecycle quirks of the extension point, memory measurements, and the decision log.

## Requirements

- macOS 26 (Tahoe). Only tested on macOS 26.7 on an Intel MacBook Pro; the build is universal, but Apple silicon and older macOS versions are untested.
- Xcode 26.
- An Apple Account added in Xcode. The free Personal Team is enough.

This uses Apple's private `com.apple.screensaver` extension point, which may break with any macOS update.

## Install

1. Clone the repository.
2. Create `Local.xcconfig` next to `Config.xcconfig` with your signing team and a bundle ID prefix of your own. It is ignored by Git.

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   BUNDLE_ID_PREFIX = com.yourname
   ```

   The prefix must be one nobody else has registered, because bundle IDs are unique across Apple. If you run `scripts/install.sh` without this file, it stops and lists the Team IDs of the "Apple Development" certificates in your keychain (Xcode creates one once you add your account).
3. Build, install to `~/Applications` and register the extension:

   ```sh
   scripts/install.sh
   killall WallpaperAgent
   ```

4. Choose PlainScreenSaver in System Settings > Wallpaper > Screen Saver.

To update, pull and run `scripts/install.sh` again. It installs to the same path, so the screen saver stays selected. The script refuses to run if another copy of the extension is registered, for example from a Debug build in Xcode, because a second copy can make macOS load the wrong one or reset your choice.

## Usage

Put your images in `~/Pictures/PlainScreenSaver`. Any format ImageIO reads works (JPEG, PNG, HEIC, ...); hidden files and other files are ignored. The folder is read each time the screen saver starts.

To change how images are picked, add `~/Pictures/PlainScreenSaver/config.json`:

```json
{"mode": "random", "interval": 60}
```

| Key | Values | Default |
|---|---|---|
| `mode` | `random`: a random image, never the same one twice in a row while it runs. `sequential`: Finder order, starting from the first image each time. | `random` |
| `interval` | Seconds between images. `0` keeps one image for the whole session. | `0` |

An invalid file falls back to the defaults. If an image cannot be loaded, the screen stays black.

## Uninstall

1. Choose another screen saver in System Settings.
2. Unregister and delete the app (replace `com.yourname` with your prefix):

   ```sh
   pluginkit -r ~/Applications/PlainScreenSaver.app/Contents/PlugIns/PlainScreenSaverExtension.appex
   rm -rf ~/Applications/PlainScreenSaver.app
   killall WallpaperAgent
   ```

3. Move the extension's data to the Trash in Finder (macOS may refuse `rm` on containers): `~/Library/Containers/com.yourname.PlainScreenSaver.Extension` and `~/Library/Application Scripts/com.yourname.PlainScreenSaver.Extension`.
4. Delete `~/Pictures/PlainScreenSaver` if you no longer want the images there.

## Support and contributing

This is a personal project, so I can't promise fixes or replies. Still, if something breaks or you have an idea, issues and pull requests are welcome.

## Credits

This project contains code derived from [AppexSaverMinimal](https://github.com/AerialScreensaver/AppexSaverMinimal/tree/bac4ce89915570046846ad046cbd8da2398882d5) by Guillaume Louel (MIT), which documents how app-extension screen savers work. The project started as a copy of that template at commit `bac4ce8`, then was renamed and cut down. Its copyright and license notice are kept in [`LICENSE-AppexSaverMinimal`](LICENSE-AppexSaverMinimal) and in the headers of the files that came from it.

## License

MIT, see [`LICENSE`](LICENSE).
