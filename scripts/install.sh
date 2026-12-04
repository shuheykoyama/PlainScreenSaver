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
settings=$(xcodebuild -project PlainScreenSaver.xcodeproj -target PlainScreenSaverExtension \
  -configuration Release -showBuildSettings 2>/dev/null)
setting() {
  printf '%s\n' "$settings" | awk -v key="$1" '$1 == key && $2 == "=" {print $3; exit}'
}

# Team IDs of the "Apple Development" certificates in the keychain: the
# certificate subject carries the team as its Organizational Unit (OU).
keychain_teams() {
  dir=$(mktemp -d)
  # Split the PEM stream into one file per certificate.
  security find-certificate -a -c "Apple Development" -p 2>/dev/null |
    awk -v dir="$dir" '/BEGIN CERT/ {n++} {print > (dir "/" n ".pem")}'
  for pem in "$dir"/*.pem; do
    [ -f "$pem" ] || continue
    openssl x509 -noout -subject -in "$pem" 2>/dev/null | sed -n 's/.*OU *= *\([A-Z0-9]*\).*/\1/p'
  done | sort -u
  rm -rf "$dir"
}

needs_setup() {
  echo "error: $1" >&2
  echo "Create Local.xcconfig next to Config.xcconfig with:" >&2
  echo "  DEVELOPMENT_TEAM = <your Team ID>" >&2
  echo "  BUNDLE_ID_PREFIX = <a reverse-DNS prefix of your own, e.g. com.yourname>" >&2
  teams=$(keychain_teams)
  if [ -n "$teams" ]; then
    echo "Team IDs found in your keychain:" >&2
    echo "$teams" | sed 's/^/  /' >&2
  fi
  exit 1
}

[ -n "$(setting DEVELOPMENT_TEAM)" ] || needs_setup "no signing team is set."
# App IDs are unique across Apple, so the placeholder prefix is almost certainly taken.
[ "$(setting BUNDLE_ID_PREFIX)" != "com.example" ] || needs_setup "the bundle ID prefix is still com.example."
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
