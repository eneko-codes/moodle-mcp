#!/bin/bash
set -euo pipefail

NAME="moodle-mcp"
APPLICATION="/Applications/Moodle.app"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

IDENTITY="${MCPB_SIGN_IDENTITY:-}"
BUILD_CHECK=0
if [ -z "$IDENTITY" ] || [ "$IDENTITY" = "-" ]; then
  if [ "${MCPB_BUILD_CHECK:-0}" = "1" ]; then
    BUILD_CHECK=1
    IDENTITY="-"
    echo "!! MCPB_BUILD_CHECK=1: signing AD HOC. This bundle is a BUILD CHECK ONLY:" >&2
    echo "!! its server cannot keep the Keychain's trust across rebuilds. Do not install it." >&2
  else
    echo "!! set MCPB_SIGN_IDENTITY to a signing identity (security find-identity -v -p codesigning)," >&2
    echo "!! or MCPB_BUILD_CHECK=1 for an ad-hoc build check that is not for use" >&2
    exit 1
  fi
fi

if [ "$BUILD_CHECK" = "1" ]; then
  OUT="$ROOT/dist/$NAME-build-check.mcpb"
  STAGE="$(mktemp -d)"
  trap 'rm -rf "$STAGE"' EXIT
  cp "$ROOT/extension/manifest.json" "$STAGE/"
else
  OUT="$ROOT/dist/$NAME.mcpb"
  STAGE="$ROOT/extension"
fi
rm -f "$OUT"

echo "==> Building $NAME (arm64)"
swift build -c release

BINARY=".build/release/$NAME"
[ -f "$BINARY" ] || { echo "!! no release binary found" >&2; exit 1; }

ARCHS="$(lipo -archs "$BINARY")"
[ "$ARCHS" = "arm64" ] || { echo "!! expected arm64 only, got: $ARCHS" >&2; exit 1; }

echo "==> Checking the embedded Info.plist survived linking"
otool -P "$BINARY" | grep -q "codes.eneko.$NAME" \
  || { echo "!! Info.plist missing from $BINARY" >&2; exit 1; }

echo "==> Staging bundle"
rm -rf "$STAGE/server"
mkdir -p "$STAGE/server"
cp "$BINARY" "$STAGE/server/$NAME"
chmod +x "$STAGE/server/$NAME"
"$ROOT/scripts/prepare-icon.sh" Resources/icon.png "$STAGE/icon.png" "$APPLICATION"

echo "==> Signing"
codesign --force --identifier "codes.eneko.$NAME" --sign "$IDENTITY" --entitlements "$ROOT/Resources/entitlements.plist" "$STAGE/server/$NAME"

echo "==> Checking the App Sandbox"
"$ROOT/scripts/check-sandbox.sh" "$STAGE/server/$NAME"

echo "==> Checking the tools"
"$ROOT/scripts/check-tools.sh" "$STAGE/server/$NAME" "$STAGE/manifest.json"

FLAGS=$(codesign -dv "$STAGE/server/$NAME" 2>&1 | grep -oE 'flags=[^ ]*' || true)
case "$FLAGS" in
  *linker-signed*) echo "!! still linker-signed ($FLAGS)" >&2; exit 1 ;;
  *) echo "    $FLAGS" ;;
esac

echo "==> Designated requirement"
REQUIREMENT=$(codesign -d -r- "$STAGE/server/$NAME" 2>&1 | grep "^designated" || true)
case "$REQUIREMENT" in
  *"certificate leaf"*) echo "    $REQUIREMENT" | sed -E 's/(subject\.CN\] = )"[^"]*"/\1"<identity>"/' ;;
  *)
    if [ "$BUILD_CHECK" = "1" ]; then
      echo "    (none: ad hoc, as asked for a build check)"
    else
      echo "!! no certificate-based designated requirement: $REQUIREMENT" >&2; exit 1
    fi
    ;;
esac

otool -P "$STAGE/server/$NAME" | grep -q "codes.eneko.$NAME" \
  || { echo "!! Info.plist lost during signing" >&2; exit 1; }

python3 -c "import json,sys; json.load(open('$STAGE/manifest.json'))" \
  || { echo "!! manifest.json is not valid JSON" >&2; exit 1; }

echo "==> Packing"
mkdir -p "$ROOT/dist"
( cd "$STAGE" && zip -qrX "$OUT" manifest.json icon.png server )

echo "==> Verifying the executable bit survived"
MODE=$(unzip -Z "$OUT" "server/$NAME" | awk 'NR==1 {print $1}')
case "$MODE" in
  *x*) echo "    mode $MODE: executable" ;;
  *)   echo "!! executable bit lost: $MODE" >&2; exit 1 ;;
esac

echo
if [ "$BUILD_CHECK" = "1" ]; then
  echo "Built $OUT ($(du -h "$OUT" | cut -f1)), signed AD HOC; the staged binary was removed."
  echo "BUILD CHECK ONLY: do not install or hand on this bundle."
  exit 0
fi
echo "Built $OUT ($(du -h "$OUT" | cut -f1)). Signed binary: $STAGE/server/$NAME"
echo "Never publish this bundle: it is signed with a personal certificate."
