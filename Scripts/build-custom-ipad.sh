#!/bin/bash
# Build the unsigned public-source iPad app on an Apple-silicon Mac.
# Split dependency and app work so successful native library caches survive a Swift compile failure.
set -euo pipefail
cd "$(dirname "$0")/.."
PHASE="${1:-all}"
case "$PHASE" in all|dependencies|native|aether|app|preflight) ;; *) echo "usage: $0 [all|dependencies|native|aether|app|preflight]" >&2; exit 2 ;; esac

export AETHER="${AETHER:-1}"
export AETHER_SLICES="${AETHER_SLICES:-ios}"
export JOBS="${JOBS:-2}"
export COMPILE_CACHE="${COMPILE_CACHE:-0}"
export MPV_SLICES="${MPV_SLICES:-ios}"
export TVBOX_APPLE_PLATFORM=ios
APP_ID="${CUSTOM_APP_ID:-com.tomw1lliam.yingxiacustom}"
OUT="$PWD/build/custom-ipad"
DERIVED="$OUT/DerivedData"
# Public-source forks do not possess the official private-script release vault.
# Keep the supported Debug configuration (including DEBUG conditions) and use
# release-style code optimization/local symbol stripping for a smaller IPA.
BUILD_CONFIGURATION="${BUILD_CONFIGURATION:-Debug}"
case "$BUILD_CONFIGURATION" in Debug|Release) ;; *) echo "Invalid BUILD_CONFIGURATION: $BUILD_CONFIGURATION" >&2; exit 2 ;; esac
if [ "$BUILD_CONFIGURATION" = Release ]; then
  if ! bash Scripts/generate-script-vault.sh --check >/dev/null; then
    echo "error: Release requires the official private-script vault; use Debug for public-source builds (Docs/PRIVATE_SCRIPTS.md)." >&2
    exit 1
  fi
fi
BUILD_OPTIMIZATIONS=(STRIP_STYLE=non-global)
if [ "$BUILD_CONFIGURATION" = Debug ]; then
  BUILD_OPTIMIZATIONS=(STRIP_SYMBOLS_Debug=YES STRIP_STYLE=non-global SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=wholemodule)
fi
if [ "$PHASE" = preflight ]; then
  printf 'Build configuration: %s\n' "$BUILD_CONFIGURATION"
  printf 'Build optimizations: %s\n' "${BUILD_OPTIMIZATIONS[*]}"
  exit 0
fi

if [ "$(uname -s)" != Darwin ] || [ "$(uname -m)" != arm64 ]; then
  echo "This custom iPad build requires an Apple-silicon macOS runner." >&2
  exit 1
fi
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-path
export JAVA_HOME="${JAVA_HOME:-$(/usr/libexec/java_home -v 19)}"
mkdir -p "$OUT"
run() {
  printf '\n== %s ==\n' "$*"
  "$@"
  df -h .
}
if [ "$PHASE" = all ] || [ "$PHASE" = dependencies ] || [ "$PHASE" = native ]; then
run Scripts/build-java-host.sh
run Scripts/build-script-host.sh
run Scripts/build-python-host.sh
# Neither the published Node framework nor the open-source scripts require a signing identity.
# Do not accept a successful Debug build with an absent CatPawOpen engine.
run Scripts/fetch-node-mobile.sh
run Scripts/package-apple-runtime.sh ios
test -s build/AppleRuntime/iphoneos/lib/libTVAppleRuntime.a
test -s build/AppleRuntime/iphoneos/Resources/JavaHost/host.jar
# On this disposable runner the packaged runtime is sufficient for Xcode.
# Preserve local/intermediate trees unless the caller explicitly opts in.
if [ "${DISCARD_JVM_WORK:-0}" = 1 ] && [ "${CI:-false}" = true ]; then
  rm -rf "$PWD/build/apple-runtime"
fi
run Scripts/build-apple-python.sh ios
run Scripts/build-apple-ffmpeg.sh
run Scripts/build-apple-libass.sh
run bash Scripts/build-custom-ipad-onnx.sh
run Scripts/build-apple-mpv.sh
fi
# Run Aether separately in CI, after the native caches have been saved. AETHER=0 still creates Xcode stand-ins.
if [ "$PHASE" = all ] || [ "$PHASE" = dependencies ] || [ "$PHASE" = aether ]; then
  run Scripts/build-apple-aether.sh
fi
case "$PHASE" in dependencies|native|aether) exit 0 ;; esac
run xcodegen generate
run Scripts/xcodebuild-cached.sh -project TVBox.xcodeproj -scheme TVBox-iOS \
  -configuration "$BUILD_CONFIGURATION" -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  "YINGXIA_APP_ID=$APP_ID" "AETHER=$AETHER" "${BUILD_OPTIMIZATIONS[@]}" build

APP="$DERIVED/Build/Products/${BUILD_CONFIGURATION}-iphoneos/TVBox-iOS.app"
test -d "$APP"
test -s "$APP/JavaHost/host.jar"
test -s "$APP/lib/lib/modules"
test -s "$APP/Frameworks/NodeMobile.framework/NodeMobile"
test -s "$APP/NodeHost/main.mjs"
test -s "$APP/Frameworks/Python.framework/Python"
test -s "$APP/PythonHost/host.py"
# The video-only app no longer embeds the iOS widget extension.
if [ -d "$APP/PlugIns" ] && find "$APP/PlugIns" -name "*.appex" -print -quit | grep -q .; then
  echo "Unexpected embedded app extension in custom iPad build" >&2; exit 1
fi
xcrun lipo -verify_arch arm64 "$APP/TVBox-iOS"
Scripts/check-java-host.sh "$APP/JavaHost/host.jar"
Scripts/check-aether-frameworks.sh "$APP"
actual_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
if [ "$actual_id" != "$APP_ID" ]; then
  echo "Unexpected app bundle identifier: $actual_id" >&2
  exit 1
fi
rm -rf "$OUT/Payload"
mkdir -p "$OUT/Payload"
ditto "$APP" "$OUT/Payload/TVBox-iOS.app"
IPA="$OUT/Yingxia-Custom-unsigned.ipa"
rm -f "$IPA"
(cd "$OUT" && zip -qry -y "$(basename "$IPA")" Payload)
unzip -tq "$IPA"
git rev-parse HEAD > "$OUT/commit.txt"
shasum -a 256 "$IPA" > "$OUT/sha256.txt"
printf '\nUnsigned custom app: %s\n' "$IPA"
