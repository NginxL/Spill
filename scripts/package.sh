#!/bin/sh
# Builds the release zip: dist/Spill-<version>.zip, signed with your Developer ID, optionally notarized.
#
#   scripts/package.sh                 signed zip, not notarized (other Macs will warn)
#   NOTARIZE=1 scripts/package.sh      also submits to Apple and staples the ticket
#
# Notarizing needs a notarytool keychain profile you create once (it asks for your Apple ID app password,
# so you do it yourself):
#   xcrun notarytool store-credentials Spill-notary --apple-id <id> --team-id <team>
# Override the name with NOTARY_PROFILE. Nothing here publishes anything: the zip lands in dist/ and the
# sha256 is written into packaging/homebrew/spill.rb. Attaching the zip to a GitHub release is your call.
# Run through the memory queue:  ~/.rosetta/bin/rosetta guard run --max-gb 6 --timeout 1800 -- scripts/package.sh
set -eu
cd "$(dirname "$0")/.."
export SPILL_RELEASE=1
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
PROFILE="${NOTARY_PROFILE:-Spill-notary}"
APP=build/Spill.app
ZIP="dist/Spill-$VERSION.zip"

scripts/build-app.sh
if [ "${NOTARIZE:-0}" = "1" ]; then
  codesign -dvv "$APP" 2>&1 | grep -q "Developer ID Application" || { echo "error: notarizing needs a Developer ID signature" >&2; exit 1; }
  mkdir -p dist
  ditto -c -k --norsrc --keepParent "$APP" dist/Spill-notarize.zip
  xcrun notarytool submit dist/Spill-notarize.zip --keychain-profile "$PROFILE" --wait
  rm -f dist/Spill-notarize.zip
  xcrun stapler staple "$APP"
  spctl --assess --type execute --verbose "$APP"
fi
mkdir -p dist
rm -f "$ZIP"
ditto -c -k --norsrc --keepParent "$APP" "$ZIP"
SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
# Keep the Homebrew cask in step with the zip.
sed -i '' -E "s/^( *version )\".*\"/\1\"$VERSION\"/; s/^( *sha256 )\".*\"/\1\"$SHA\"/" packaging/homebrew/spill.rb
echo "$ZIP"
echo "sha256 $SHA"
