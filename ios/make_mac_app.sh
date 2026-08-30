#!/usr/bin/env bash
# Build Drunkva as a native macOS app from the same SwiftUI sources as the iOS
# target. Needs only Command Line Tools - no Xcode.
#
#   ./make_mac_app.sh && open build/Drunkva.app
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Drunkva.app"
SDK="$(xcrun --show-sdk-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling $(find Drunkva -name '*.swift' | wc -l | tr -d ' ') Swift files"
swiftc -O -target arm64-apple-macos14.0 -sdk "$SDK" \
  -framework SwiftUI -framework AppKit -framework MapKit \
  -o "$APP/Contents/MacOS/Drunkva" \
  $(find Drunkva -name '*.swift')

# Icon: reuse the iOS 1024px art, downsampled into an .icns.
ICONSET="build/Drunkva.iconset"
SOURCE_ICON="Drunkva/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size "$SOURCE_ICON" --out "$ICONSET/icon_${size}x${size}.png" > /dev/null
  double=$((size * 2))
  sips -z $double $double "$SOURCE_ICON" --out "$ICONSET/icon_${size}x${size}@2x.png" > /dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key>
	<string>Drunkva</string>
	<key>CFBundleDisplayName</key>
	<string>Drunkva</string>
	<key>CFBundleIdentifier</key>
	<string>com.drunkva.mac</string>
	<key>CFBundleExecutable</key>
	<string>Drunkva</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSAppTransportSecurity</key>
	<dict>
		<key>NSAllowsLocalNetworking</key>
		<true/>
	</dict>
</dict>
PLIST
echo "</plist>" >> "$APP/Contents/Info.plist"

# Ad-hoc signature, so Gatekeeper lets a locally built app run.
codesign --force --deep --sign - "$APP"

echo "Built $APP"
