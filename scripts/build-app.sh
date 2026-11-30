#!/bin/sh
# Builds build/Spill.app (release) and signs it with a stable identity so macOS keeps the
# Accessibility and Screen Recording grants across rebuilds. Run through the guard queue:
#   ~/.rosetta/bin/rosetta guard run --max-gb 6 --timeout 1800 -- scripts/build-app.sh
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product Spill
APP=build/Spill.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Spill "$APP/Contents/MacOS/Spill"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Prefer an Apple Development certificate (stable designated requirement); fall back to ad-hoc.
IDENTITY="${SPILL_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/{print $2; exit}')}"
if [ -n "$IDENTITY" ]; then
  codesign --force --options runtime --timestamp=none --sign "$IDENTITY" "$APP"
else
  echo "warning: no Apple Development identity; ad-hoc signing (permissions reset on every rebuild)" >&2
  codesign --force --sign - "$APP"
fi
codesign --verify --verbose=1 "$APP"
echo "built $APP"
