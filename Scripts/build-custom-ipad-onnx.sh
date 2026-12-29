#!/bin/bash
# Use the upstream recipe's pinned iOS static ONNX Runtime for video models, without compiling any TTS or non-iOS slice.
set -euo pipefail
cd "$(dirname "$0")/.."
CACHE="${TVBOX_SHERPA_CACHE:-$HOME/Library/Caches/tvbox-sherpa-onnx}"
LINK="$PWD/build/SherpaOnnx/SherpaOnnx.xcframework"
# This is exactly the cache key of the upstream full-platform recipe, including its extra source files.
FULL_SIGNATURE="$( (sed -n '/^# RECIPE$/,/^# END$/p' Scripts/build-apple-sherpa-onnx.sh; cat Scripts/sherpa-onnx-extras/*) | shasum -a 256 | cut -c1-16)"
FULL="$CACHE/$FULL_SIGNATURE/SherpaOnnx.xcframework"
VERSION="$(sed -n 's/^ORT_VERSION=\(.*\)$/\1/p' Scripts/build-apple-sherpa-onnx.sh)"
test -n "$VERSION"
SIGNATURE="$( (cat "$0"; printf '%s\n' "$VERSION") | shasum -a 256 | cut -c1-16)-ort-ios"
OUTPUT="$CACHE/$SIGNATURE/SherpaOnnx.xcframework"
link() {
  mkdir -p "$(dirname "$LINK")"
  [ "$(readlink "$LINK" 2>/dev/null)" = "$1" ] || { rm -rf "$LINK"; ln -s "$1" "$LINK"; }
}
# Device-only artifact preferred; an exact legacy recipe is safe and avoids a new download.
if [ -f "$OUTPUT/Info.plist" ]; then link "$OUTPUT"; exit 0; fi
if [ -f "$FULL/Info.plist" ]; then link "$FULL"; exit 0; fi
mkdir -p "$CACHE"
mkdir "$CACHE/lock" 2>/dev/null || { echo "Another ONNX build is running (or remove $CACHE/lock)" >&2; exit 1; }
WORK="$(mktemp -d "$CACHE/ort-ios.XXXXXXXX")"
trap 'rm -rf "$WORK"; rmdir "$CACHE/lock"' EXIT
curl --retry 3 -fsSL -o "$WORK/ort-ios.zip" "https://github.com/csukuangfj/onnxruntime-libs/releases/download/v$VERSION/onnxruntime-ios-static-xcframework-$VERSION.xcframework.zip"
unzip -q "$WORK/ort-ios.zip" -d "$WORK"
ORT="$WORK/onnxruntime.xcframework/ios-arm64/onnxruntime.framework/onnxruntime"
test -s "$ORT"
xcrun lipo -verify_arch arm64 "$ORT"
# The C interface is already vendored under Vendor/OnnxRuntimeC. Do not include SherpaOnnxC headers.
cp "$ORT" "$WORK/libSherpaOnnx.a"
xcodebuild -create-xcframework -library "$WORK/libSherpaOnnx.a" -output "$WORK/SherpaOnnx.xcframework" >/dev/null
mkdir -p "$(dirname "$OUTPUT")"
mv "$WORK/SherpaOnnx.xcframework" "$OUTPUT"
link "$OUTPUT"
echo "ONNX Runtime $VERSION ARM64 device archive ready: $OUTPUT"
