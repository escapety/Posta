#!/bin/bash
set -e

APP_NAME="Posta"
BUILD_DIR=".build/release"
APP_BUNDLE="${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS="${CONTENTS}/MacOS"
RESOURCES="${CONTENTS}/Resources"

echo "=== Building ${APP_NAME} ==="

# 1. Release build
echo "[1/5] Compiling (release mode)..."
swift build -c release 2>&1 | tail -1

# 2. Create .app bundle structure
echo "[2/5] Creating app bundle..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS}"
mkdir -p "${RESOURCES}"

# 3. Copy files
echo "[3/5] Assembling..."
cp "${BUILD_DIR}/${APP_NAME}" "${MACOS}/${APP_NAME}"
cp "Resources/Info.plist" "${CONTENTS}/Info.plist"
cp "Resources/AppIcon.icns" "${RESOURCES}/AppIcon.icns"

# 4. Ad-hoc code sign (required for stable Accessibility permission)
echo "[4/5] Code signing (ad-hoc)..."
codesign --force --deep --sign - "${APP_BUNDLE}"

# 5. Remove quarantine attribute
echo "[5/5] Finalizing..."
xattr -cr "${APP_BUNDLE}" 2>/dev/null || true

# Done
APP_SIZE=$(du -sh "${APP_BUNDLE}" | cut -f1)
echo ""
echo "=== Build Complete ==="
echo "  App:  $(pwd)/${APP_BUNDLE}"
echo "  Size: ${APP_SIZE}"
echo ""
echo "To install:"
echo "  cp -r ${APP_BUNDLE} /Applications/"
echo ""
echo "To run:"
echo "  open ${APP_BUNDLE}"
