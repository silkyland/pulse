#!/usr/bin/env bash
# Builds Pulse.app signed with Developer ID, notarizes it with Apple, staples the ticket
# and produces build/Pulse-<version>.zip that opens on any Mac without a Gatekeeper warning.
#
# One-time setup (done by the developer, never stored in this repo):
#   1. Xcode ▸ Settings ▸ Accounts ▸ Manage Certificates ▸ + ▸ Developer ID Application
#   2. xcrun notarytool store-credentials pulse-notary --apple-id <id> --team-id <team>
#      (uses an app-specific password from account.apple.com; kept in the login keychain)
set -euo pipefail
cd "$(dirname "$0")/.."
PROFILE="${NOTARY_PROFILE:-pulse-notary}"

if ! security find-identity -v -p codesigning | grep -q '"Developer ID Application:'; then
  echo "No 'Developer ID Application' certificate in the keychain. See step 1 above." >&2; exit 1
fi
if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  echo "No notary credentials named '$PROFILE'. See step 2 above." >&2; exit 1
fi

./scripts/build-app.sh
APP=build/Pulse.app
codesign -dv "$APP" 2>&1 | grep -q "Authority=Developer ID Application" \
  || { echo "Pulse.app is not signed with Developer ID" >&2; exit 1; }

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
UPLOAD=build/Pulse-upload.zip
ditto -c -k --keepParent "$APP" "$UPLOAD"
echo "Uploading to Apple's notary service (usually 1–5 minutes)…"
xcrun notarytool submit "$UPLOAD" --keychain-profile "$PROFILE" --wait --output-format json \
  | tee build/notary-result.json
grep -q '"status" *: *"Accepted"' build/notary-result.json || {
  ID=$(grep -o '"id" *: *"[^"]*"' build/notary-result.json | head -1 | cut -d'"' -f4)
  echo "Notarization was not accepted. Apple's log:" >&2
  xcrun notarytool log "$ID" --keychain-profile "$PROFILE" >&2; exit 1; }

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl -a -vvv -t exec "$APP"
rm -f "$UPLOAD"
ditto -c -k --keepParent "$APP" "build/Pulse-$VERSION.zip"
echo "Ready to share: $(pwd)/build/Pulse-$VERSION.zip"
