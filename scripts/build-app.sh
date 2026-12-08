#!/usr/bin/env bash
# Builds Pulse.app (release, Apple Silicon) into ./build
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Pulse"

if [ ! -f Resources/AppIcon.icns ]; then
  swift scripts/make-icon.swift Resources
  iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns
  rm -rf Resources/AppIcon.iconset
fi

APP=build/Pulse.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Pulse"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
mkdir -p "$APP/Contents/Resources/th.lproj"
cat > "$APP/Contents/Resources/th.lproj/InfoPlist.strings" <<'STRINGS'
"NSAppleEventsUsageDescription" = "Pulse จะขอรหัสผ่านผู้ดูแลระบบของ Mac เฉพาะตอนที่คุณหยุดโปรเซสของระบบเท่านั้น";
"NSHumanReadableCopyright" = "© 2026 Bundit Nuntates · Devded.com";
STRINGS

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Pulse</string>
  <key>CFBundleDisplayName</key><string>Pulse</string>
  <key>CFBundleIdentifier</key><string>com.devded.pulse</string>
  <key>CFBundleExecutable</key><string>Pulse</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>th</string></array>
  <key>NSHumanReadableCopyright</key><string>© 2026 Bundit Nuntates · Devded.com</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Pulse asks macOS for your administrator password only when you stop a process owned by the system.</string>
</dict>
</plist>
PLIST

# Signing. SIGN_IDENTITY overrides; otherwise use the first "Developer ID Application"
# identity (for sharing), then "Apple Development" (runs on this Mac), then ad-hoc.
IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
  IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Developer ID Application: [^"]*"' | head -1 | tr -d '"' || true)
fi
if [ -z "$IDENTITY" ]; then
  IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Apple Development: [^"]*"' | head -1 | tr -d '"' || true)
fi
if [ -n "$IDENTITY" ]; then
  # Hardened runtime so the same build can be notarized once a Developer ID exists.
  codesign --force --options runtime --timestamp=none \
    --entitlements scripts/Pulse.entitlements --sign "$IDENTITY" "$APP"
  echo "Signed with: $IDENTITY"
else
  codesign --force --sign - "$APP"
  echo "Signed ad-hoc (no signing identity found)"
fi
codesign --verify --strict "$APP"
echo "Built $(pwd)/$APP"
