#!/usr/bin/env bash
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# Build, sign, and package Niteo.app into a distributable macOS DMG.
# Usage:
#   Local ad-hoc signed DMG:
#     ./scripts/package_dmg.sh
#   Signed & notarized release DMG (requires Apple Developer Program):
#     DEVELOPER_ID="Developer ID Application: Tu Nombre (TEAMID)" \
#     NOTARY_PROFILE="niteo-notary" \
#     ./scripts/package_dmg.sh

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build-release"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Niteo"
VERSION="${VERSION:-1.0.0}"
DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-macOS.dmg"

echo "==> Generando proyecto Xcode con XcodeGen..."
xcodegen generate --spec "$ROOT_DIR/project.yml" --project "$ROOT_DIR"

echo "==> Compilando ${APP_NAME} (Release)..."
if [[ -n "${DEVELOPER_ID:-}" ]]; then
  xcodebuild \
    -project "$ROOT_DIR/Niteo.xcodeproj" \
    -scheme Niteo \
    -configuration Release \
    -derivedDataPath "$BUILD_DIR" \
    CODE_SIGN_STYLE=Manual \
    "CODE_SIGN_IDENTITY=$DEVELOPER_ID" \
    "OTHER_CODE_SIGN_FLAGS=--options=runtime" \
    build
else
  xcodebuild \
    -project "$ROOT_DIR/Niteo.xcodeproj" \
    -scheme Niteo \
    -configuration Release \
    -derivedDataPath "$BUILD_DIR" \
    build
fi

APP_PATH="$BUILD_DIR/Build/Products/Release/${APP_NAME}.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Error: No se encontró $APP_PATH" >&2
  exit 1
fi

echo "==> Verificando firma de ${APP_NAME}.app..."
codesign --verify --deep --strict --verbose=2 "$APP_PATH"

echo "==> Creando imagen DMG en $DMG_PATH..."
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR/staging"
cp -R "$APP_PATH" "$DIST_DIR/staging/"
ln -s /Applications "$DIST_DIR/staging/Applications"

hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DIST_DIR/staging" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$DIST_DIR/staging"

if [[ -n "${DEVELOPER_ID:-}" ]]; then
  echo "==> Firmando DMG con $DEVELOPER_ID..."
  codesign --force --sign "$DEVELOPER_ID" --timestamp "$DMG_PATH"
fi

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "==> Enviando DMG a notarización de Apple (perfil: $NOTARY_PROFILE)..."
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG_PATH"
  echo "==> DMG firmado y notarizado correctamente."
fi

echo "✅ Paquete listo: $DMG_PATH"
