#!/bin/sh
# Build Release straight into ~/Applications and register only that copy.
# Xcode registers every app it builds with LaunchServices, which also
# registers the embedded extension, so the app must be built where it will
# live: two registered copies can make the system load the wrong one.
set -eu
cd "$(dirname "$0")/.."

xcodebuild -project PlainSaver.xcodeproj -scheme PlainSaver -configuration Release \
  -derivedDataPath build -allowProvisioningUpdates -quiet \
  install DSTROOT="$HOME" INSTALL_PATH=/Applications

pluginkit -a "$HOME/Applications/PlainSaver.app/Contents/PlugIns/PlainSaverExtension.appex"

# Expect exactly one line, under ~/Applications.
pluginkit -m -v -D -A -i com.shuheykoyama.PlainSaver.Extension
echo "Next: killall WallpaperAgent, then reopen System Settings and check the selection."
