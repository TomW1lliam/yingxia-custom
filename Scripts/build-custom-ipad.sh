#!/bin/bash
# Build an unsigned, public-source iPad baseline on an Apple-silicon Mac.
# Keep upstream application code intact until this baseline builds successfully.
set -euo pipefail
cd "$(dirname "$0")/.."

export AETHER="${AETHER:-0}"
export JOBS="${JOBS:-2}"
export COMPILE_CACHE="${COMPILE_CACHE:-0}"
export MPV_SLICES="${MPV_SLICES:-ios}"
APP_ID="${CUSTOM_APP_ID:-com.tomw1lliam.yingxiacustom}"
OUT="$PWD/build/custom-ipad"
DERIVED="$OUT/DerivedData"

if [ "$(uname -s)" != Darwin ] || [ "$(uname -m)" != arm64 ]; then
  echo "This baseline requires an Apple-silicon macOS runner." >&2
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
run Scripts/build-apple-sherpa-onnx.sh
run Scripts/build-apple-mpv.sh
run Scripts/build-apple-aether.sh
run xcodegen generate
run Scripts/xcodebuild-cached.sh -project TVBox.xcodeproj -scheme TVBox-iOS \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  "YINGXIA_APP_ID=$APP_ID" "AETHER=$AETHER" build

APP="$DERIVED/Build/Products/Debug-iphoneos/TVBox-iOS.app"
test -d "$APP"
test -s "$APP/JavaHost/host.jar"
test -s "$APP/lib/lib/modules"
test -s "$APP/Frameworks/NodeMobile.framework/NodeMobile"
test -s "$APP/NodeHost/main.mjs"
test -s "$APP/Frameworks/Python.framework/Python"
test -s "$APP/PythonHost/host.py"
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
IPA="$OUT/Yingxia-Custom-baseline-unsigned.ipa"
rm -f "$IPA"
(cd "$OUT" && zip -qry -y "$(basename "$IPA")" Payload)
unzip -tq "$IPA"
git rev-parse HEAD > "$OUT/commit.txt"
shasum -a 256 "$IPA" > "$OUT/sha256.txt"
printf '\nUnsigned baseline: %s\n' "$IPA"
