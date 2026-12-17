#!/bin/zsh
# Builds a release zip and updates the update feed (docs/latest.json).
# Usage: scripts/release.sh "What's new in one sentence"
# Optional signing (skipped when these are not set):
#   DEV_ID_APP="Developer ID Application: Your Name (TEAMID)"   signs with your Apple certificate
#   NOTARY_PROFILE="melcolm-notary"                             notarizes (made once with: xcrun notarytool store-credentials)
set -e
cd "$(dirname "$0")/.."
NOTES="${1:-Bug fixes and improvements.}"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" Info.plist)
./build.sh
APP="build/Melcolm All-in-One.app"
if [ -n "$DEV_ID_APP" ]; then
  codesign --force --deep --options runtime --timestamp --sign "$DEV_ID_APP" "$APP"
  codesign --verify --deep --strict "$APP"
else
  echo "NOTE: not signed with a Developer ID. Other Macs will show an 'unidentified developer' warning."
fi
mkdir -p dist
ZIP="dist/MelcolmAIO-$VERSION.zip"
rm -f "$ZIP"; ditto -c -k --keepParent "$APP" "$ZIP"
if [ -n "$DEV_ID_APP" ] && [ -n "$NOTARY_PROFILE" ]; then
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"; ditto -c -k --keepParent "$APP" "$ZIP"
fi
# Point the update feed at the download page and record this version.
DOMAIN=$(python3 -c "import json;print(json.load(open('docs/latest.json'))['url'].split('/')[2])")
cat > docs/latest.json <<JSON
{
  "version": "$VERSION",
  "build": $BUILD,
  "url": "https://$DOMAIN/download.html",
  "notes": "$NOTES"
}
JSON
echo "Built $ZIP"
echo "Next: upload $ZIP to your download link, then publish docs/ (the new latest.json tells running apps)."
