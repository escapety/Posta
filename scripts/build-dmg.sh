#!/bin/bash
set -e

APP_NAME="Posta"
VERSION="1.0.0"
DMG_NAME="${APP_NAME}-${VERSION}"
DMG_FILE="${DMG_NAME}.dmg"
APP_BUNDLE="${APP_NAME}.app"
STAGING_DIR=".dmg-staging"

echo "=== Building ${APP_NAME} v${VERSION} DMG ==="
echo ""

# Step 1: Build the .app
echo "[1/4] Building app..."
bash "$(dirname "$0")/build-app.sh"
echo ""

# Step 2: Prepare staging directory
echo "[2/4] Preparing DMG contents..."
rm -rf "${STAGING_DIR}" "${DMG_FILE}"
mkdir -p "${STAGING_DIR}"
cp -r "${APP_BUNDLE}" "${STAGING_DIR}/"
ln -s /Applications "${STAGING_DIR}/Applications"

# Step 3: Create compressed read-only DMG directly
echo "[3/4] Creating DMG..."
hdiutil create \
    -srcfolder "${STAGING_DIR}" \
    -volname "${APP_NAME}" \
    -fs HFS+ \
    -format UDZO \
    -imagekey zlib-level=9 \
    "${DMG_FILE}" \
    -quiet

# Step 4: Cleanup
echo "[4/4] Cleaning up..."
rm -rf "${STAGING_DIR}"

# Summary
DMG_SIZE=$(du -sh "${DMG_FILE}" | cut -f1)
echo ""
echo "=== DMG Build Complete ==="
echo "  File: $(pwd)/${DMG_FILE}"
echo "  Size: ${DMG_SIZE}"
echo ""
echo "Share this file. Recipients can:"
echo "  1. Double-click the .dmg to mount it"
echo "  2. Drag Posta.app into Applications"
echo "  3. Launch from Applications or Spotlight"
