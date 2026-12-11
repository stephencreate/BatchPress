#!/bin/bash
set -e
cd "$(dirname "$0")"

APP_NAME="Batchpress"
VERSION="6.4"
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
    <key>CFBundleVersion</key><string>${BUNDLE_VERSION}0</string>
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

# ── Update appcast.xml for this version ───────────────────────────────────────
DMG_BYTES=$(stat -f%z "$DMG_NAME" 2>/dev/null || stat -c%s "$DMG_NAME" 2>/dev/null || echo "0")
BUNDLE_VERSION=$(echo "$VERSION" | tr -d '.')
TODAY=$(date -u "+%a, %d %b %Y %H:%M:%S +0000")

# Build the new appcast item (no edSignature — ad-hoc signed build)
NEW_ITEM="        <!-- VERSION $VERSION - current release -->
        <item>
            <title>BatchPress $VERSION</title>
            <sparkle:releaseNotesLink>https://batchpress.carrd.co</sparkle:releaseNotesLink>
            <pubDate>$TODAY</pubDate>
            <sparkle:version>${BUNDLE_VERSION}0</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
            <enclosure
                url=\"https://github.com/stephencreate/BatchPress/releases/download/v$VERSION/$DMG_NAME\"
                sparkle:version=\"${BUNDLE_VERSION}0\"
                sparkle:shortVersionString=\"$VERSION\"
                type=\"application/octet-stream\"
                length=\"$DMG_BYTES\"/>
        </item>"

# Insert new item at top of channel (after <language> line), only if not already present
if ! grep -q "VERSION $VERSION" appcast.xml 2>/dev/null; then
    # Mark old "current release" comments as previous
    sed -i '' 's/<!-- VERSION .* - current release -->/<!-- VERSION \0 - previous release -->/' appcast.xml 2>/dev/null || true
    # Insert new item after <language> line
    sed -i '' "/<language>en<\/language>/a\\
\\
$NEW_ITEM
" appcast.xml 2>/dev/null || true
    echo "  ✓ appcast.xml updated for v$VERSION"
else
    echo "  (appcast.xml already has v$VERSION entry)"
fi

# ── GitHub: commit, tag, release ──────────────────────────────────────────────
echo ""
echo "• Pushing source to GitHub (stephencreate/BatchPress)…"

# Init repo if needed
if [ ! -d ".git" ]; then
    echo "  △ No git repo here. Initialising…"
    git init -b main
    git remote add origin https://github.com/stephencreate/BatchPress.git
fi

# Stage everything except the built app and tmp files
git add -A
git reset HEAD "$BUNDLE" 2>/dev/null || true
git reset HEAD "BatchPress_tmp.dmg" 2>/dev/null || true
git reset HEAD "dmg_staging" 2>/dev/null || true

# Only commit if there's something staged
if ! git diff --cached --quiet; then
    read -rp "Commit message [$VERSION update]: " MSG
    MSG="${MSG:-$VERSION update}"
    git commit -m "$MSG"
else
    echo "  (Nothing new to commit)"
fi

# Push
if git push -u origin main 2>/dev/null; then
    echo "  → Pushed to stephencreate/BatchPress"
else
    echo "  × Push failed — check GitHub credentials and try:"
    echo "    gh auth login"
fi

# Tag + GitHub release
TAG="v$VERSION"
if git rev-parse "$TAG" >/dev/null 2>&1; then
    echo "  (Tag $TAG already exists — skipping release)"
else
    git tag "$TAG"
    git push origin "$TAG" 2>/dev/null || true

    if command -v gh >/dev/null 2>&1; then
        echo "• Creating GitHub release $TAG…"
        # Also create a versionless copy so the /latest/download/BatchPress.dmg link always works
        cp "$DMG_NAME" "BatchPress.dmg"
        gh release create "$TAG" "$DMG_NAME" "BatchPress.dmg" \
            --title "BatchPress $TAG" \
            --notes "## What's new in $TAG

$(git log --oneline -5 2>/dev/null | sed 's/^/- /')

## Install
Download $DMG_NAME, open it, drag Batchpress.app to Applications.
First launch: right-click → Open to bypass Gatekeeper." 2>/dev/null \
        && echo "  ✓ Release $TAG created → https://github.com/stephencreate/BatchPress/releases/tag/$TAG" \
        || echo "  × Release creation failed — create manually at github.com/stephencreate/BatchPress/releases"
    else
        echo "  △ gh CLI not found — tag pushed, create release at:"
        echo "    https://github.com/stephencreate/BatchPress/releases/new?tag=$TAG"
    fi
fi
echo ""
echo "  ✓ Build complete → $DMG_NAME"
