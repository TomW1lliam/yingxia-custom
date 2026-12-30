#!/bin/bash
# A real semantic compile (not a parse/dry-run) of the iOS App and TVCore sources.
# Static product only: no IPA, no runtime embedding, and no private-script vault.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = arm64 ] || { echo "iOS semantic preflight requires arm64 macOS" >&2; exit 1; }
OUT="$PWD/build/semantic-preflight"
mkdir -p "$OUT"
SPEC="$PWD/.ios-semantic-preflight.generated.yml"
trap 'rm -f "$SPEC"' EXIT
python3 Scripts/make-ios-semantic-preflight.py "$SPEC"
xcodegen generate --spec "$SPEC"
# Debug is intentional: retain the public source configuration's DEBUG branches.
# Unoptimized whole-module compilation checks cross-file declarations without expensive optimized code generation.
xcodebuild -project TVBoxSemanticPreflight.xcodeproj -scheme TVBox-iOS-Semantic \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath "$OUT/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  SWIFT_OPTIMIZATION_LEVEL=-Onone SWIFT_COMPILATION_MODE=wholemodule SWIFT_TREAT_WARNINGS_AS_ERRORS=NO \
  "AETHER=${AETHER:-1}" build
test -s "$OUT/DerivedData/Build/Products/Debug-iphoneos/TVBoxSemanticPreflight.framework/TVBoxSemanticPreflight"
echo "iOS semantic compile passed: all app Swift files and TVCore (no IPA was produced)"
