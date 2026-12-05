#!/usr/bin/env zsh
# Render the README screenshots into docs/images from sample data.
# Run from a terminal app that had Screen Recording permission when it launched: the test captures its own window.
set -euo pipefail
cd "${0:A:h}/.."

# Link against the installed SDK, as build-app.sh does, so windows get the current macOS appearance.
sdk=$(xcrun --sdk macosx --show-sdk-path)
LOCKIN_README_SCREENSHOTS=$PWD/docs/images swift test \
  -Xswiftc -Xclang-linker -Xswiftc -isysroot -Xswiftc -Xclang-linker -Xswiftc "$sdk" \
  --filter ReadmeScreenshotTests
