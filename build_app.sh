#!/bin/bash
set -e

# Build the app
cd "$(dirname "$0")"
APP_NAME="$(sed -n 's/.*static let name = "\(.*\)".*/\1/p' Sources/Keykode/AppInfo.swift)"
VERSION="$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/Keykode/AppInfo.swift)"
if [[ -z "${APP_NAME}" ]]; then
    echo "Unable to read app name from Sources/Keykode/AppInfo.swift" >&2
    exit 1
fi
if [[ -z "${VERSION}" ]]; then
    echo "Unable to read app version from Sources/Keykode/AppInfo.swift" >&2
    exit 1
fi
swift build -c release

# Create app bundle
APP_PATH="$(pwd)/.build/release/${APP_NAME}.app"
CONTENTS_PATH="${APP_PATH}/Contents"
MACOS_PATH="${CONTENTS_PATH}/MacOS"
RESOURCES_PATH="${CONTENTS_PATH}/Resources"

rm -rf "${APP_PATH}"
mkdir -p "${MACOS_PATH}"
mkdir -p "${RESOURCES_PATH}"

# Copy executable
cp ".build/release/${APP_NAME}" "${MACOS_PATH}/${APP_NAME}"

# Copy app icon
cp Resources/AppIcon.icns "${RESOURCES_PATH}/AppIcon.icns"

# Create Info.plist
cat > "${CONTENTS_PATH}/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.keykode.app</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>27.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo "App bundle created at: ${APP_PATH}"

codesign --force --deep --sign - --options runtime "$APP_PATH"
codesign --verify --deep --strict "$APP_PATH"

DIST_DIR="${DIST_DIR:-$(pwd)/dist}"
DIST_APP="${DIST_DIR}/${APP_NAME}.app"
DIST_ZIP="${DIST_DIR}/${APP_NAME}-${VERSION}.zip"
mkdir -p "$DIST_DIR"
rm -rf "$DIST_APP" "$DIST_ZIP"
ditto "$APP_PATH" "$DIST_APP"
ditto -c -k --keepParent "$DIST_APP" "$DIST_ZIP"

echo "App bundle copied to: ${DIST_APP}"
echo "App archive created at: ${DIST_ZIP}"
