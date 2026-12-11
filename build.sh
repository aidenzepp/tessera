#!/bin/sh
# Builds Tessera.app:
#   1. tests the Faber engine (core/)
#   2. compiles it to Swift with `faber build --target swift`
#   3. compiles Faber's Swift runtime into a static library
#   4. compiles the AppKit host (app/Sources) with the generated engine
#   5. assembles, and ad-hoc signs, build/Tessera.app
#
# Environment:
#   FABER          faber binary (default: faber on PATH, then .toolchain/bin/faber)
#   FABER_HOME_DIR HOME to run faber with; Faber unpacks its Swift runtime into
#                  <dir>/.cache/faber (default: your HOME). Set it when HOME
#                  isn't writable, e.g. in a sandbox.
#   SIGN_IDENTITY  codesign identity (default "-", ad hoc). A stable identity
#                  keeps the Accessibility grant across rebuilds.
#   SKIP_TESTS=1   skip `faber test`
set -eu

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Tessera.app"

FABER="${FABER:-$(command -v faber || true)}"
if [ -z "$FABER" ] && [ -x "$ROOT/.toolchain/bin/faber" ]; then
    FABER="$ROOT/.toolchain/bin/faber"
fi
if [ -z "$FABER" ]; then
    echo "error: faber not found; run ./scripts/install-faber.sh" >&2
    exit 1
fi
FABER_HOME_DIR="${FABER_HOME_DIR:-$HOME}"
mkdir -p "$FABER_HOME_DIR"
faber() { HOME="$FABER_HOME_DIR" "$FABER" "$@"; }

SWIFTC="${SWIFTC:-$(xcrun --find swiftc 2>/dev/null)}"
SDK="${SDK:-$(xcrun --sdk macosx --show-sdk-path 2>/dev/null)}"
TARGET="arm64-apple-macos15.0"
# Keep compiler caches inside build/ (works in sandboxes, easy to clean).
export CLANG_MODULE_CACHE_PATH="$BUILD/module-cache"
SWIFT_FLAGS="-sdk $SDK -target $TARGET -module-cache-path $CLANG_MODULE_CACHE_PATH -swift-version 5 -O"

echo "==> faber $(faber --version | awk '{print $2}')"
if [ "${SKIP_TESTS:-0}" != "1" ]; then
    echo "==> Testing engine"
    faber test "$ROOT/core" | tail -1
fi

echo "==> Compiling engine to Swift"
rm -rf "$BUILD/gen"
mkdir -p "$BUILD/gen" "$BUILD/obj" "$CLANG_MODULE_CACHE_PATH"
faber build "$ROOT/core" --target swift -o "$BUILD/gen/faber-out" >/dev/null
# The app supplies its own entry point: drop the engine's demo `main` call
# and rename its holder so the file is declarations only.
sed -e '/^Main\.main()$/d' -e 's/^struct Main {/struct TesseraCoreDemo {/' \
    "$BUILD/gen/faber-out/main.swift" > "$BUILD/gen/TesseraCore.swift"

RUNTIME="$(ls -td "$FABER_HOME_DIR"/.cache/faber/faber-runtime-*/runtime/swift/Sources/FaberRuntime 2>/dev/null | head -1)"
if [ -z "$RUNTIME" ]; then
    echo "error: Faber's Swift runtime was not found under $FABER_HOME_DIR/.cache/faber" >&2
    exit 1
fi

echo "==> Compiling Faber Swift runtime"
(cd "$BUILD/obj" && "$SWIFTC" $SWIFT_FLAGS -parse-as-library -module-name FaberRuntime \
    -emit-module -emit-module-path FaberRuntime.swiftmodule \
    -static -emit-library -o libFaberRuntime.a "$RUNTIME"/*.swift)

echo "==> Compiling Tessera"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
"$SWIFTC" $SWIFT_FLAGS -module-name Tessera \
    -I "$BUILD/obj" -L "$BUILD/obj" -lFaberRuntime \
    -framework AppKit -framework SwiftUI -framework Carbon -framework ServiceManagement \
    "$ROOT"/app/Sources/*.swift "$BUILD/gen/TesseraCore.swift" \
    -o "$APP/Contents/MacOS/Tessera"

cp "$ROOT/app/Resources/Info.plist" "$APP/Contents/Info.plist"

if [ ! -f "$BUILD/AppIcon.icns" ]; then
    echo "==> Drawing icon"
    "$SWIFTC" $SWIFT_FLAGS "$ROOT/app/Tools/MakeIcon.swift" -o "$BUILD/obj/MakeIcon"
    "$BUILD/obj/MakeIcon" "$BUILD/AppIcon.icns"
fi
cp "$BUILD/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

echo "==> Signing (${SIGN_IDENTITY:--})"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"

echo "==> Built $APP"
