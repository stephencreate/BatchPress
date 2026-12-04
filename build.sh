#!/bin/bash
set -e
cd "$(dirname "$0")"

APP_NAME="Batchpress"
VERSION="6.1"
BUNDLE="$APP_NAME.app"
CONTENTS="$BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
SCRIPTS_RES="$RESOURCES/Scripts"

echo "=== BatchPress v$VERSION Build ==="
echo "Cleaning..."
rm -rf "$BUNDLE"
mkdir -p "$MACOS" "$SCRIPTS_RES" "$RESOURCES"

echo "Compiling Swift..."
swiftc \
    Sources/Batchpress/AppDelegate.swift \
    Sources/Batchpress/MainViewController.swift \
    Sources/Batchpress/main.swift \
    -o "$MACOS/$APP_NAME" \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
    -target arm64-apple-macosx13.0 \
    -framework Cocoa \
    -O 2>&1

echo "Copying scripts..."
cp Scripts/BatchExportPDF.jsx "$SCRIPTS_RES/"
cp Scripts/BatchExportPS.jsx     "$SCRIPTS_RES/"
cp Scripts/BatchExportAI.jsx     "$SCRIPTS_RES/"
cp Scripts/BatchPackageINDD.jsx  "$SCRIPTS_RES/"

echo "Building icon..."
# Always copy PNG fallback first
if [ -f "Resources/AppIcon.png" ]; then
    cp "Resources/AppIcon.png" "$RESOURCES/AppIcon.png"
fi
# Try to build proper .icns
if [ -d "Resources/AppIcon.iconset" ]; then
    iconutil -c icns "Resources/AppIcon.iconset" -o "$RESOURCES/AppIcon.icns" 2>/dev/null && echo "  Icon built OK (.icns)" || echo "  Using PNG fallback"
fi

echo "Writing Info.plist..."
cat > "$CONTENTS/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>BatchPress</string>
    <key>CFBundleDisplayName</key><string>BatchPress</string>
    <key>CFBundleIdentifier</key><string>com.stephenunderwood.batchpress</string>
    <key>CFBundleVersion</key><string>610</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIconName</key><string>AppIcon</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHumanReadableCopyright</key><string>Copyright 2026 Stephen Underwood. All rights reserved.</string>
    <key>NSAppleEventsUsageDescription</key><string>BatchPress needs to control Adobe InDesign, Photoshop, and Illustrator to run export scripts.</string>
    <key>NSAppleScriptEnabled</key><true/>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
    <key>SUFeedURL</key><string>https://raw.githubusercontent.com/stephencreate/batchpress-releases/main/appcast.xml</string>
</dict>
</plist>
PLIST

echo "Signing (ad-hoc)..."
codesign --force --deep --sign - "$BUNDLE" 2>/dev/null

echo "Removing quarantine..."
xattr -cr "$BUNDLE" 2>/dev/null

echo ""
echo "Build complete: $BUNDLE"
echo ""
echo "Creating DMG..."
DMG_NAME="BatchPress_v${VERSION}.dmg"
DMG_TMP="dmg_staging"
rm -f "$DMG_NAME"
rm -rf "$DMG_TMP"
mkdir -p "$DMG_TMP"

# Copy app and Applications symlink
cp -R "$BUNDLE" "$DMG_TMP/"
ln -s /Applications "$DMG_TMP/Applications"

# Copy background if it exists
if [ -f "Resources/dmg_background.png" ]; then
    mkdir -p "$DMG_TMP/.background"
    cp "Resources/dmg_background.png" "$DMG_TMP/.background/background.png"
fi

# Create initial DMG
hdiutil create \
    -volname "BatchPress $VERSION" \
    -srcfolder "$DMG_TMP" \
    -ov \
    -format UDRW \
    -fs HFS+ \
    "BatchPress_tmp.dmg" 2>/dev/null

# Mount it
MOUNT=$(hdiutil attach -readwrite -noverify -noautoopen "BatchPress_tmp.dmg" 2>/dev/null | grep "/Volumes/" | awk '{print $NF}')

if [ -n "$MOUNT" ]; then
    # Use AppleScript to set icon positions and window size
    # Run with || true so a Finder/Gatekeeper hiccup never kills the build
    osascript << APPLESCRIPT 2>/dev/null || true
tell application "Finder"
    tell disk "BatchPress $VERSION"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {100, 100, 660, 440}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 100
        -- Position app icon left, Applications right
        set position of item "Batchpress.app"  of container window to {165, 180}
        set position of item "Applications"     of container window to {445, 180}
        close
        open
        update without registering applications
        delay 2
        close
    end tell
end tell
APPLESCRIPT

    # Eject
    hdiutil detach "$MOUNT" 2>/dev/null || true
    sleep 1
fi

# Convert to compressed read-only DMG
# Give the volume a moment to fully detach before converting
sleep 1
if ! hdiutil convert "BatchPress_tmp.dmg" \
        -format UDZO \
        -imagekey zlib-level=9 \
        -o "$DMG_NAME" 2>/dev/null; then
    echo "  (DMG compress step skipped — using uncompressed tmp)"
    mv "BatchPress_tmp.dmg" "$DMG_NAME"
fi

rm -f "BatchPress_tmp.dmg" 2>/dev/null || true
rm -rf "$DMG_TMP"

echo ""
echo "==================================="
echo "  BatchPress v$VERSION ready!"
echo "  App: $BUNDLE"
echo "  DMG: $DMG_NAME"
echo "==================================="
echo ""
echo "Share: $DMG_NAME"
echo "Users: open DMG, drag BatchPress to Applications folder"
echo "First launch: right-click > Open (bypasses Gatekeeper)"
