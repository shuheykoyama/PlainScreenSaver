# PlainScreenSaver

<p align="center">
  <img src=".github/thumbnail.png" width="428" alt="PlainScreenSaver thumbnail: a campfire on a forest riverbank, framed by corner crop marks">
</p>

A macOS screensaver that shows your own images full screen, with nothing else: no transitions, no zoom, no clock. It is built as a screensaver app extension instead of a legacy `.saver`, so it does not leave hundreds of megabytes behind in `legacyScreenSaver` after you unlock.

This is a personal project, tested only on macOS 26 (Tahoe) on an Intel MacBook Pro. It uses Apple's private `com.apple.screensaver` extension point, which may break with any macOS update.

## Use

1. Put images (anything ImageIO reads: JPEG, PNG, HEIC, ...) in `~/Pictures/PlainScreenSaver`.
2. Optionally add `~/Pictures/PlainScreenSaver/config.json`:

   ```json
   {"mode": "random", "interval": 60}
   ```

   `mode` is `random` or `sequential` (Finder order); `interval` is seconds between images, `0` to keep one image. Without the file: `random`, `0`.
3. Build and register with `scripts/install.sh` (needs Xcode and your own signing team in the project), then run `killall WallpaperAgent`.
4. Choose PlainScreenSaver in System Settings > Wallpaper > Screen Saver.

## Credits

This project contains code derived from [AppexSaverMinimal](https://github.com/AerialScreensaver/AppexSaverMinimal) by Guillaume Louel (MIT), which documents how app-extension screensavers work. The project started as a copy of its template at commit `bac4ce8` and was then renamed and cut down. Its copyright and license notice are kept in `LICENSE-AppexSaverMinimal` and in the headers of the files that came from it.

## License

MIT, see `LICENSE`.
