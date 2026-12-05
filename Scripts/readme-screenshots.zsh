#!/usr/bin/env zsh
# Capture the README screenshots in docs/images from the built app, opened on sample data (see SampleData.swift).
# Run from a terminal app that had Screen Recording permission when it launched, with the Mac in dark mode.
set -euo pipefail
cd "${0:A:h}/.."

Scripts/build-app.sh

# A copy under its own bundle identifier runs beside an installed Lock In and keeps its own preferences.
# Without URL types it never receives lockin:// links meant for the real app.
work=$(mktemp -d)
bundle_id=app.lockin.mac.readme-screenshots
app="$work/Lock In.app"
pid=""
quit() {
  kill "$pid" 2>/dev/null || true
  while kill -0 "$pid" 2>/dev/null; do sleep 0.1; done
  pid=""
}
# The app is gone before its preferences are deleted, so it can't write them back as it quits.
cleanup() {
  [[ -n $pid ]] && quit
  defaults delete "$bundle_id" 2>/dev/null || true
  rm -f ~/Library/Preferences/$bundle_id.plist
  rm -rf "$work"
}
trap cleanup EXIT

ditto "dist/Lock In.app" "$app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $bundle_id" -c "Delete :CFBundleURLTypes" "$app/Contents/Info.plist"
codesign --force --sign - --entitlements Resources/LockIn.entitlements "$app"

# Prints the window number of the largest on-screen window owned by the given process, or nothing.
window_of() {
  swift - "$1" <<'EOF'
import CoreGraphics
let pid = Int(CommandLine.arguments[1])!
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
let area: ([String: Any]) -> Double = {
    let bounds = $0[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0)
}
let owned = windows.filter { $0[kCGWindowOwnerPID as String] as? Int == pid && $0[kCGWindowLayer as String] as? Int == 0 }
if let main = owned.max(by: { area($0) < area($1) }), let number = main[kCGWindowNumber as String] as? Int { print(number) }
EOF
}

# shoot <page> <work view mode> <image name>
shoot() {
  local page=$1 mode=$2 name=$3 data window=""
  data="$work/data-$name"
  mkdir "$data"
  defaults delete "$bundle_id" 2>/dev/null || true
  defaults write "$bundle_id" workViewMode -string "$mode"

  # open, unlike running the binary, makes the app active, so its window draws as the one in use.
  open -n --env LOCKIN_SAMPLE_DATA="$data" --env LOCKIN_SAMPLE_PAGE="$page" "$app"
  for _ in {1..50}; do
    pid=$(pgrep -f "$app/Contents/MacOS/LockIn" || true)
    [[ -n $pid ]] && window=$(window_of "$pid")
    [[ -n $window ]] && break
    sleep 0.2
  done
  if [[ -z $window ]]; then
    print -u2 "Lock In didn't open a window for $page."
    exit 1
  fi
  # Lets the window finish appearing and the graph fit itself.
  sleep 2

  if ! screencapture -x -o -l "$window" "docs/images/$name.png"; then
    print -u2 "screencapture failed: give this terminal Screen Recording permission and relaunch it."
    exit 1
  fi
  print -r -- "Captured docs/images/$name.png"

  quit
}

shoot focus Graph focus
shoot work Graph work-graph
shoot work List work-list
shoot history Graph history
shoot distractions Graph distractions
