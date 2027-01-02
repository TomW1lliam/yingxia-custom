#!/bin/bash
# Build the unsigned public-source iPad app on an Apple-silicon Mac.
# Split dependency and app work so successful native library caches survive a Swift compile failure.
set -euo pipefail
cd "$(dirname "$0")/.."
PHASE="${1:-all}"
case "$PHASE" in all|dependencies|native|java|python|hosts|media|aether|app|preflight) ;; *) echo "usage: $0 [all|dependencies|native|java|python|hosts|media|aether|app|preflight]" >&2; exit 2 ;; esac

export AETHER="${AETHER:-1}"
export AETHER_SLICES="${AETHER_SLICES:-ios}"
export JOBS="${JOBS:-2}"
export COMPILE_CACHE="${COMPILE_CACHE:-0}"
export MPV_SLICES="${MPV_SLICES:-ios}"
export TVBOX_APPLE_PLATFORM=ios
APP_ID="${CUSTOM_APP_ID:-com.tomw1lliam.yingxiacustom}"
# Version is scoped to the custom iPad build, without rewriting the shared Xcode project.
CUSTOM_MARKETING_VERSION="${CUSTOM_MARKETING_VERSION:-}"
CUSTOM_BUILD_NUMBER="${CUSTOM_BUILD_NUMBER:-}"
VERSION_ARGS=()
if [ -n "$CUSTOM_MARKETING_VERSION" ] || [ -n "$CUSTOM_BUILD_NUMBER" ]; then
  if ! [[ "$CUSTOM_MARKETING_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$CUSTOM_BUILD_NUMBER" =~ ^[0-9]+$ ]]; then
    echo "Invalid or incomplete custom version/build number" >&2; exit 1
  fi
  VERSION_ARGS=("MARKETING_VERSION=$CUSTOM_MARKETING_VERSION" "CURRENT_PROJECT_VERSION=$CUSTOM_BUILD_NUMBER")
fi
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
# A cache may replace a build only after an exact recipe hit and structural checks.
# Save each completed runtime independently in CI, rather than waiting for every media engine.
JAVA_DEVICE="$PWD/build/AppleRuntime/iphoneos"
PYTHON_DEVICE="$PWD/build/ApplePython/iphoneos"
valid_java() {
  [ -s "$JAVA_DEVICE/lib/libTVAppleRuntime.a" ] &&
  [ -s "$JAVA_DEVICE/include/jni.h" ] &&
  [ -s "$JAVA_DEVICE/include/jni_md.h" ] &&
  [ -s "$JAVA_DEVICE/Resources/lib/lib/modules" ] &&
  [ -s "$JAVA_DEVICE/Resources/lib/lib/security/cacerts" ] &&
  [ -s "$JAVA_DEVICE/Resources/JavaHost/apple-bindings.jar" ] &&
  [ -s "$JAVA_DEVICE/Resources/JavaHost/host.jar" ] &&
  [ -s "$PWD/build/JavaHost/host.jar" ] &&
  [ -x "$PWD/build/JavaHost/jre/bin/java" ] &&
  CONFIGURATION=Release bash Scripts/check-apple-runtime.sh "$JAVA_DEVICE" &&
  bash Scripts/check-java-host.sh "$JAVA_DEVICE/Resources/JavaHost/host.jar" "$PWD/build/JavaHost/host.jar" &&
  xcrun lipo -verify_arch arm64 "$JAVA_DEVICE/lib/libTVAppleRuntime.a" &&
  python3 Scripts/check-custom-runtime-cache.py java "$JAVA_DEVICE" "$PWD/build/JavaHost"
}
valid_python() {
  [ -s "$PYTHON_DEVICE/Frameworks/Python.framework/Python" ] &&
  [ -s "$PYTHON_DEVICE/PythonHost/host.py" ] &&
  [ -s "$PYTHON_DEVICE/PythonHost/cancellation.py" ] &&
  [ -s "$PYTHON_DEVICE/PythonHost/base/spider.py" ] &&
  [ -s "$PYTHON_DEVICE/python/lib/python3.14/encodings/__init__.py" ] &&
  xcrun lipo -verify_arch arm64 "$PYTHON_DEVICE/Frameworks/Python.framework/Python" &&
  python3 Scripts/check-custom-runtime-cache.py python "$PYTHON_DEVICE"
}
combined=false
case "$PHASE" in all|dependencies|native) combined=true ;; esac
if [ "$combined" = true ] || [ "$PHASE" = java ]; then
  if [ "${JAVA_RUNTIME_CACHE_HIT:-false}" = true ] && valid_java; then
    echo "Java runtime exact cache validated; skipping JVM/host rebuild"
  else
    echo "Java runtime cache unavailable or invalid; rebuilding"
    # Never merge corrupt cache contents into a fresh output. Only remove CI build products.
    if [ "${JAVA_RUNTIME_CACHE_HIT:-false}" = true ] && [ "${CI:-false}" = true ]; then
      rm -rf "$JAVA_DEVICE" "$PWD/build/JavaHost"
    fi
    run Scripts/build-java-host.sh
    run Scripts/package-apple-runtime.sh ios
    run python3 Scripts/check-custom-runtime-cache.py --write java "$JAVA_DEVICE" "$PWD/build/JavaHost"
    valid_java
  fi
  if [ "${DISCARD_JVM_WORK:-0}" = 1 ] && [ "${CI:-false}" = true ]; then
    rm -rf "$PWD/build/apple-runtime"
  fi
fi
if [ "$combined" = true ] || [ "$PHASE" = python ]; then
  if [ "${PYTHON_RUNTIME_CACHE_HIT:-false}" = true ] && valid_python; then
    echo "Python runtime exact cache validated; skipping device Python rebuild"
  else
    echo "Python runtime cache unavailable or invalid; rebuilding"
    run Scripts/build-apple-python.sh ios
    run python3 Scripts/check-custom-runtime-cache.py --write python "$PYTHON_DEVICE"
    valid_python
  fi
fi
if [ "$combined" = true ] || [ "$PHASE" = hosts ]; then
  run Scripts/build-script-host.sh
  run Scripts/build-python-host.sh
  # CatPawOpen is required even for a public-source Debug build.
  run Scripts/fetch-node-mobile.sh
fi
if [ "$combined" = true ] || [ "$PHASE" = media ]; then
  run Scripts/build-apple-ffmpeg.sh
  run Scripts/build-apple-libass.sh
  run bash Scripts/build-custom-ipad-onnx.sh
  run Scripts/build-apple-mpv.sh
fi
# Run Aether separately in CI, after the native caches have been saved. AETHER=0 still creates Xcode stand-ins.
if [ "$PHASE" = all ] || [ "$PHASE" = dependencies ] || [ "$PHASE" = aether ]; then
  run Scripts/build-apple-aether.sh
fi
case "$PHASE" in dependencies|native|java|python|hosts|media|aether) exit 0 ;; esac
# Fail before Xcode if a restored runtime is missing or has changed since validation.
valid_java
valid_python
run xcodegen generate
run Scripts/xcodebuild-cached.sh -project TVBox.xcodeproj -scheme TVBox-iOS \
  -configuration "$BUILD_CONFIGURATION" -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  "YINGXIA_APP_ID=$APP_ID" "AETHER=$AETHER" "${BUILD_OPTIMIZATIONS[@]}" ${VERSION_ARGS[@]+"${VERSION_ARGS[@]}"} build

APP="$DERIVED/Build/Products/${BUILD_CONFIGURATION}-iphoneos/TVBox-iOS.app"
test -d "$APP"
test -s "$APP/JavaHost/host.jar"
test -s "$APP/lib/lib/modules"
test -s "$APP/Frameworks/NodeMobile.framework/NodeMobile"
test -s "$APP/NodeHost/main.mjs"
xcrun lipo -verify_arch arm64 "$APP/Frameworks/NodeMobile.framework/NodeMobile"
xcrun nm -gU "$APP/Frameworks/NodeMobile.framework/NodeMobile" > "$OUT/node-exports.txt"
grep -Eq '[[:space:]]_node_start$' "$OUT/node-exports.txt"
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
if [ -n "$CUSTOM_MARKETING_VERSION" ]; then
  actual_version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Info.plist")
  actual_build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Info.plist")
  if [ "$actual_version" != "$CUSTOM_MARKETING_VERSION" ] || [ "$actual_build" != "$CUSTOM_BUILD_NUMBER" ]; then
    echo "Unexpected custom app version: $actual_version ($actual_build)" >&2; exit 1
  fi
  printf 'Verified custom app version: %s (%s)\n' "$actual_version" "$actual_build"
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
