#!/bin/bash
# Packages the already-built TunnelMC executable into a double-clickable
# TunnelMC.app you can drag into /Applications.
#
# Usage:
#   swift build -c release   # build first, if you haven't already
#   ./package-app.sh

set -e

APP_NAME="TunnelMC"
BUILD_DIR=".build/release"
APP_DIR="${APP_NAME}.app"

# Where to find the playit-cli binary — check the project folder first
# (bundled in the source zip), then fall back to the previously compiled location.
if [ -f "./playit-cli" ]; then
    PLAYIT_BINARY="./playit-cli"
else
    PLAYIT_BINARY="$HOME/Library/Application Support/TunnelMC/playit-agent-src-v0.15.25/target/release/playit-cli"
fi

if [ ! -f "${BUILD_DIR}/${APP_NAME}" ]; then
    echo "Error: ${BUILD_DIR}/${APP_NAME} not found."
    echo "Run 'swift build -c release' first."
    exit 1
fi

echo "Creating ${APP_DIR}..."
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS"
mkdir -p "${APP_DIR}/Contents/Resources"

cp "${BUILD_DIR}/${APP_NAME}" "${APP_DIR}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_DIR}/Contents/MacOS/${APP_NAME}"

# --- Bundle playit-cli ---
if [ -f "${PLAYIT_BINARY}" ]; then
    echo "Bundling playit-cli into app..."
    cp "${PLAYIT_BINARY}" "${APP_DIR}/Contents/Resources/playit-cli"
    chmod +x "${APP_DIR}/Contents/Resources/playit-cli"
    echo "playit-cli bundled."
else
    echo "Warning: playit-cli not found at:"
    echo "  ${PLAYIT_BINARY}"
    echo "The tunnel won't work out of the box for new users."
    echo "Use 'Build from Source' inside the app to compile it first, then re-run this script."
fi

# --- Build .icns from AppIcon.png ---
if [ -f "AppIcon.png" ]; then
    echo "Building app icon..."
    ICONSET="AppIcon.iconset"
    rm -rf "${ICONSET}"
    mkdir -p "${ICONSET}"

    sips -z 16 16     AppIcon.png --out "${ICONSET}/icon_16x16.png"       &>/dev/null
    sips -z 32 32     AppIcon.png --out "${ICONSET}/icon_16x16@2x.png"    &>/dev/null
    sips -z 32 32     AppIcon.png --out "${ICONSET}/icon_32x32.png"       &>/dev/null
    sips -z 64 64     AppIcon.png --out "${ICONSET}/icon_32x32@2x.png"    &>/dev/null
    sips -z 128 128   AppIcon.png --out "${ICONSET}/icon_128x128.png"     &>/dev/null
    sips -z 256 256   AppIcon.png --out "${ICONSET}/icon_128x128@2x.png"  &>/dev/null
    sips -z 256 256   AppIcon.png --out "${ICONSET}/icon_256x256.png"     &>/dev/null
    sips -z 512 512   AppIcon.png --out "${ICONSET}/icon_256x256@2x.png"  &>/dev/null
    sips -z 512 512   AppIcon.png --out "${ICONSET}/icon_512x512.png"     &>/dev/null
    sips -z 1024 1024 AppIcon.png --out "${ICONSET}/icon_512x512@2x.png"  &>/dev/null

    iconutil -c icns "${ICONSET}" -o "${APP_DIR}/Contents/Resources/AppIcon.icns"
    rm -rf "${ICONSET}"
    echo "Icon built."
else
    echo "No AppIcon.png found, skipping icon."
fi

cat > "${APP_DIR}/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.tunnelmc.app</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
</dict>
</plist>
PLIST

# ad-hoc code sign so macOS Gatekeeper doesn't flag it as damaged
codesign --force --deep --sign - "${APP_DIR}" 2>/dev/null || true

echo ""
echo "Done. ${APP_DIR} is ready."
echo "Drag it into /Applications, or run: open ${APP_DIR}"


echo "Creating ${APP_DIR}..."
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS"
mkdir -p "${APP_DIR}/Contents/Resources"

cp "${BUILD_DIR}/${APP_NAME}" "${APP_DIR}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_DIR}/Contents/MacOS/${APP_NAME}"

# --- Build .icns from AppIcon.png ---
if [ -f "AppIcon.png" ]; then
    echo "Building app icon..."
    ICONSET="AppIcon.iconset"
    rm -rf "${ICONSET}"
    mkdir -p "${ICONSET}"

    # macOS needs icons at multiple resolutions inside an .iconset folder
    sips -z 16 16     AppIcon.png --out "${ICONSET}/icon_16x16.png"       &>/dev/null
    sips -z 32 32     AppIcon.png --out "${ICONSET}/icon_16x16@2x.png"    &>/dev/null
    sips -z 32 32     AppIcon.png --out "${ICONSET}/icon_32x32.png"       &>/dev/null
    sips -z 64 64     AppIcon.png --out "${ICONSET}/icon_32x32@2x.png"    &>/dev/null
    sips -z 128 128   AppIcon.png --out "${ICONSET}/icon_128x128.png"     &>/dev/null
    sips -z 256 256   AppIcon.png --out "${ICONSET}/icon_128x128@2x.png"  &>/dev/null
    sips -z 256 256   AppIcon.png --out "${ICONSET}/icon_256x256.png"     &>/dev/null
    sips -z 512 512   AppIcon.png --out "${ICONSET}/icon_256x256@2x.png"  &>/dev/null
    sips -z 512 512   AppIcon.png --out "${ICONSET}/icon_512x512.png"     &>/dev/null
    sips -z 1024 1024 AppIcon.png --out "${ICONSET}/icon_512x512@2x.png"  &>/dev/null

    iconutil -c icns "${ICONSET}" -o "${APP_DIR}/Contents/Resources/AppIcon.icns"
    rm -rf "${ICONSET}"
    echo "Icon built."
    ICON_PLIST="    <key>CFBundleIconFile</key>
    <string>AppIcon</string>"
else
    echo "No AppIcon.png found, skipping icon."
    ICON_PLIST=""
fi

cat > "${APP_DIR}/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.tunnelmc.app</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
</dict>
</plist>
PLIST

# ad-hoc code sign so macOS Gatekeeper doesn't flag it as damaged
codesign --force --deep --sign - "${APP_DIR}" 2>/dev/null || true

echo "Done. ${APP_DIR} is ready."
echo "Drag it into /Applications, or run: open ${APP_DIR}"
