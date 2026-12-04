#!/bin/sh
# Build Release straight into ~/Applications and register only that copy.
# Xcode registers every app it builds with LaunchServices, which also
# registers the embedded extension, so the app must be built where it will
# live: two registered copies can make the system load the wrong one, and
# WallpaperAgent resets the screensaver choice to the default when it
# restarts while the chosen copy is unregistered and another one exists.
set -eu
cd "$(dirname "$0")/.."

# Signing team and bundle ID come from Config.xcconfig and Local.xcconfig.
setting() {
  xcodebuild -project PlainScreenSaver.xcodeproj -target PlainScreenSaverExtension -configuration Release \
    -showBuildSettings 2>/dev/null | awk -v key="$1" '$1 == key && $2 == "=" {print $3; exit}'
}
if [ -z "$(setting DEVELOPMENT_TEAM)" ]; then
  echo "error: no signing team. Create Local.xcconfig next to Config.xcconfig with:" >&2
  echo "  DEVELOPMENT_TEAM = <your Team ID>" >&2
  echo "  BUNDLE_ID_PREFIX = <a reverse-DNS prefix you own, e.g. com.yourname>" >&2
  exit 1
fi
id=$(setting PRODUCT_BUNDLE_IDENTIFIER)
appex="$HOME/Applications/PlainScreenSaver.app/Contents/PlugIns/PlainScreenSaverExtension.appex"

# Refuses to go on while a copy outside ~/Applications is registered.
check_single_copy() {
  others=$(pluginkit -m -v -D -A -i "$id" | awk -F'\t' 'NF > 1 {print $NF}' | grep -vxF "$appex" || true)
  if [ -n "$others" ]; then
    echo "error: other copies of $id are registered:" >&2
    echo "$others" | sed 's/^/  /' >&2
    echo "Remove each with: pluginkit -r <path>  (and delete the app if it is a build product)" >&2
    exit 1
  fi
}

check_single_copy

xcodebuild -project PlainScreenSaver.xcodeproj -scheme PlainScreenSaver -configuration Release \
  -derivedDataPath build -allowProvisioningUpdates -quiet \
  install DSTROOT="$HOME" INSTALL_PATH=/Applications

pluginkit -a "$appex"
check_single_copy

# Expect exactly one line, under ~/Applications.
pluginkit -m -v -D -A -i "$id"
echo "Next: killall WallpaperAgent, then reopen System Settings and check the selection."
