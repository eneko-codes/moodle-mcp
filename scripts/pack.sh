#!/bin/bash
# Builds the release binary, signs it with a real identity and packs it into a .mcpb
# Claude extension bundle.
#
# An .mcpb is a zip with manifest.json at its root. There is no dependency on the
# `mcpb` CLI here: zip is enough, and it keeps the toolchain to what macOS ships.
#
#   MCPB_SIGN_IDENTITY="Apple Development: …" ./scripts/pack.sh
#   MCPB_BUILD_CHECK=1 ./scripts/pack.sh     # no certificate: an ad-hoc build check only
set -euo pipefail

NAME="moodle-mcp"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# A real identity is required, not merely preferred. The Keychain item's access list
# names this program by its designated requirement; an ad-hoc signature has none, so
# the trust would die with every rebuild and the unattended read would fail. The
# certificate's subject carries its holder's name: no binary is ever attached to a release or
# published anywhere (a GitHub release carries the source only).
#
# The one exception is asked for by name: MCPB_BUILD_CHECK=1 signs ad hoc so that a
# machine with no certificate (a CI runner) can prove the script and its guards still
# work. What it makes is a build check, never something to install.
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

# A build check never touches the real bundle or the real signed binary: it is staged in
# a temporary folder and packed under its own name.
if [ "$BUILD_CHECK" = "1" ]; then
  OUT="$ROOT/dist/$NAME-build-check.mcpb"
  STAGE="$(mktemp -d)"
  trap 'rm -rf "$STAGE"' EXIT
  cp "$ROOT/extension/manifest.json" "$ROOT/extension/icon.png" "$STAGE/"
else
  OUT="$ROOT/dist/$NAME.mcpb"
  STAGE="$ROOT/extension"
fi
# Removed before anything else, so a failed run never leaves the previous bundle looking new.
rm -f "$OUT"

# Apple silicon only. A universal build doubles the bundle and takes far longer to link.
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
[ -f "$STAGE/icon.png" ] || { echo "!! icon.png missing from $STAGE" >&2; exit 1; }
rm -rf "$STAGE/server"
mkdir -p "$STAGE/server"
cp "$BINARY" "$STAGE/server/$NAME"
chmod +x "$STAGE/server/$NAME"

# The identifier is pinned rather than inferred, because the designated requirement
# quotes it. Keep it in step with CFBundleIdentifier in Resources/Info.plist.
echo "==> Signing"
codesign --force --identifier "codes.eneko.$NAME" --sign "$IDENTITY" "$STAGE/server/$NAME"

# The linker's own ad-hoc signature is flagged linker-signed; the signature above must
# have replaced it, even in a build check.
FLAGS=$(codesign -dv "$STAGE/server/$NAME" 2>&1 | grep -oE 'flags=[^ ]*' || true)
case "$FLAGS" in
  *linker-signed*) echo "!! still linker-signed ($FLAGS)" >&2; exit 1 ;;
  *) echo "    $FLAGS" ;;
esac

# The designated requirement is what the Keychain access list anchors to. Printing it
# makes a silent regression to ad hoc visible at build time.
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
# -X drops resource forks and extra attributes.
( cd "$STAGE" && zip -qrX "$OUT" manifest.json icon.png server )

echo "==> Verifying the executable bit survived"
MODE=$(unzip -Z "$OUT" "server/$NAME" | awk 'NR==1 {print $1}')
case "$MODE" in
  *x*) echo "    mode $MODE — executable" ;;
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
