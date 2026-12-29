#!/bin/bash
# Builds the AetherEngine player engine (Docs/aether-engine.md, issue #6588): Packages/AetherBridge as the dynamic
# framework YXAether (AetherEngine 7.83.1 with Vendor/Aether/Patches compiled in, App/AetherBridging.swift its only door), for iOS, the iOS
# Simulator, tvOS, the tvOS Simulator and the Mac (arm64 + x86_64). Next to it go the FFmpeg frameworks AetherEngine
# calls (its own LGPL FFmpeg build, FFmpegBuild, as published: dynamic, Aether-prefixed, so they never meet the app's
# static FFmpeg). The app embeds all of them and links none (App/AetherEngineLoader.swift loads YXAether at run time).
# Output: build/Aether/ (Vendor/Aether/Frameworks links to it). Cached per recipe and scope, like mpv's.
# AETHER_SLICES=ios builds iOS device ARM64 only; all (default) keeps the upstream multi-platform build.
set -euo pipefail
cd "$(dirname "$0")/.."
CACHE="${TVBOX_AETHER_CACHE:-$HOME/Library/Caches/tvbox-aether}"
PACKAGE="$PWD/Packages/AetherBridge"
PATCHES="$PWD/Vendor/Aether/Patches"
SLICES="${AETHER_SLICES:-all}"
case "$SLICES" in ios|all) ;; *) echo "AETHER_SLICES must be ios or all" >&2; exit 2 ;; esac
COPY_XCFRAMEWORK="$PWD/Scripts/copy-aether-xcframework.py"
NAMES=$(sed -n 's#^ *- framework: Vendor/Aether/Frameworks/\(.*\)\.xcframework$#\1#p' project.yml)
[ -n "$NAMES" ] || { echo "No AetherEngine frameworks in project.yml" >&2; exit 1; }
SIGNATURE="$({ printf '%s\n' "$SLICES"; sed -n '/^# RECIPE$/,/^# END$/p' "$0"; cat "$COPY_XCFRAMEWORK" "$PACKAGE/Package.swift" "$PACKAGE/Package.resolved" "$PACKAGE"/Sources/YXAether/*.swift "$PATCHES"/*.patch; } | shasum -a 256 | cut -c1-16)"
OUTPUT="$CACHE/$SIGNATURE"
LINK="$PWD/build/Aether"
link() {
  [ "$(readlink "$LINK" 2>/dev/null)" = "$OUTPUT" ] || { rm -rf "$LINK"; ln -s "$OUTPUT" "$LINK"; }
}
mkdir -p build

# AETHER=0: the app is built without AetherEngine (project.yml, Docs/aether-engine.md), so there is nothing to build.
# Xcode still checks the xcframeworks named by project.yml. Use empty multi-platform stand-ins when disabled;
# the cached real frameworks remain untouched, and enabling the engine links the appropriate scope back.
case "${AETHER:-1}" in
  1) ;;
  0)
    STANDINS="$PWD/build/AetherStandIns"
    rm -rf "$STANDINS"; mkdir -p "$STANDINS"
    for name in $NAMES; do
      libraries=
      for slice in 'ios-arm64|ios|' 'ios-arm64_x86_64-simulator|ios|simulator' 'tvos-arm64|tvos|' \
          'tvos-arm64_x86_64-simulator|tvos|simulator' 'macos-arm64_x86_64|macos|'; do
        IFS='|' read -r id platform variant <<< "$slice"
        mkdir -p "$STANDINS/$name.xcframework/$id/$name.framework"
        archs="<string>arm64</string>"; [[ $id == *x86_64* ]] && archs+="<string>x86_64</string>"
        libraries+="<dict><key>LibraryIdentifier</key><string>$id</string><key>LibraryPath</key><string>$name.framework</string>"
        libraries+="<key>SupportedArchitectures</key><array>$archs</array><key>SupportedPlatform</key><string>$platform</string>"
        libraries+="${variant:+<key>SupportedPlatformVariant</key><string>$variant</string>}</dict>"
      done
      printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
        "<key>AvailableLibraries</key><array>$libraries</array>" \
        '<key>CFBundlePackageType</key><string>XFWK</string><key>XCFrameworkFormatVersion</key><string>1.0</string>' \
        '</dict></plist>' > "$STANDINS/$name.xcframework/Info.plist"
    done
    rm -rf "$LINK"; ln -s "$STANDINS" "$LINK"
    echo "AETHER=0: AetherEngine stays out of the app; empty stand-ins in $STANDINS for Xcode's check"
    exit 0
    ;;
  *) echo "AETHER is 0 (no AetherEngine) or 1 (the default), not '$AETHER'" >&2; exit 1 ;;
esac

complete() {
  local dir=$1 name
  for name in $NAMES; do
    [ -s "$dir/$name.xcframework/Info.plist" ] || return 1
    python3 "$COPY_XCFRAMEWORK" "$SLICES" "$dir/$name.xcframework" || return 1
  done
}
if complete "$OUTPUT"; then
  link
  echo "AetherEngine is up to date ($SLICES): $OUTPUT"
  exit 0
fi
mkdir -p "$CACHE"
mkdir "$CACHE/lock" 2>/dev/null || { echo "Another AetherEngine build is running (or remove $CACHE/lock)" >&2; exit 1; }
trap 'rmdir "$CACHE/lock"' EXIT

# RECIPE
WORK="$CACHE/work"
# Xcode doesn't rebuild a package dependency when only the traits enabled on it change (Package.swift's
# `traits:`), so a DerivedData built without them would be reused as it is: each Package.swift gets its own.
# So do our patches, which change the checkout inside it.
DERIVED="$WORK/DerivedData-$(cat "$PACKAGE/Package.swift" "$PATCHES"/*.patch | shasum -a 256 | cut -c1-8)"
rm -rf "$OUTPUT.partial"; mkdir -p "$OUTPUT.partial" "$WORK"
(cd "$PACKAGE" && xcodebuild -resolvePackageDependencies -scheme AetherBridge -derivedDataPath "$DERIVED" \
  -onlyUsePackageVersionsFromResolvedFile > "$WORK/resolve.log" 2>&1) || { tail -40 "$WORK/resolve.log"; exit 1; }
ENGINE="$DERIVED/SourcePackages/checkouts/AetherEngine"
patched() { for patch in "$PATCHES"/*.patch; do git -C "$ENGINE" apply --reverse --check "$patch" 2>/dev/null || return 1; done; }
# Package checkouts are read-only. A checkout an interrupted build patched already is left alone.
patched || { chmod -R u+w "$ENGINE/Sources"; for patch in "$PATCHES"/*.patch; do git -C "$ENGINE" apply "$patch"; done; }
frameworks=()
# LibDovi has no x86_64 tvOS Simulator slice, so that one is arm64 only (Apple silicon Macs).
if [ "$SLICES" = ios ]; then
  targets=('iOS|iphoneos|ARCHS=arm64')
else
  targets=('iOS|iphoneos|' 'iOS Simulator|iphonesimulator|' 'tvOS|appletvos|' 'tvOS Simulator|appletvsimulator|ARCHS=arm64' 'macOS|macosx|')
fi
for entry in "${targets[@]}"; do
  IFS='|' read -r platform sdk archs <<< "$entry"
  echo "Building YXAether for $platform"
  # Release, every architecture of the platform (the Mac app is universal). The package's own Package.resolved pins
  # AetherEngine and its dependencies (FFmpegBuild, LibDovi), so every build compiles the same sources.
  (cd "$PACKAGE" && xcodebuild -scheme AetherBridge -destination "generic/platform=$platform" -configuration Release \
    -derivedDataPath "$DERIVED" -onlyUsePackageVersionsFromResolvedFile ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
    ${archs:+"$archs"} build > "$WORK/build-$sdk.log" 2>&1) || { tail -40 "$WORK/build-$sdk.log"; exit 1; }
  patched || { echo "Xcode put AetherEngine's sources back without our patches" >&2; exit 1; }
  products="$DERIVED/Build/Products/Release-$sdk"
  [ "$sdk" = macosx ] && products="$DERIVED/Build/Products/Release"
  framework="$products/PackageFrameworks/YXAether.framework"
  [ -d "$framework" ] || { echo "No YXAether.framework in $products" >&2; exit 1; }
  # Its own copy per platform: the next build writes over the products folder.
  mkdir -p "$WORK/slices/$sdk"
  rm -rf "$WORK/slices/$sdk/YXAether.framework"
  cp -R "$framework" "$WORK/slices/$sdk/"
  # AetherEngine's resources (the silent Atmos clip its Atmos/E-AC-3 JOC path plays, its privacy manifest) are a
  # SwiftPM bundle next to the framework, not in it. Its `Bundle.module` looks in the main bundle's resources and in
  # the resources of the binary it is compiled into, and traps when neither has it (#7125: every E-AC-3 Atmos title
  # quit the app), so the bundle goes into YXAether.framework's resources.
  resources="$products/AetherEngine_AetherEngine.bundle"
  [ -d "$resources" ] || { echo "No AetherEngine_AetherEngine.bundle in $products" >&2; exit 1; }
  if [ "$sdk" = macosx ]; then
    cp -R "$resources" "$WORK/slices/$sdk/YXAether.framework/Versions/A/Resources/"
  else
    cp -R "$resources" "$WORK/slices/$sdk/YXAether.framework/"
  fi
  # The app runs on iOS and tvOS 17.0 and loads YXAether only on 17.4 or later (`AetherEngineLoader`). An embedded
  # framework that claims a newer system than the app is refused by App Store validation, so it claims the app's.
  case "$sdk" in
    # Mach-O platform numbers (vtool knows no name for the tvOS Simulator).
    iphoneos) vplatform=2 ;; iphonesimulator) vplatform=7 ;;
    appletvos) vplatform=3 ;; appletvsimulator) vplatform=8 ;; *) vplatform= ;;
  esac
  if [ -n "$vplatform" ]; then
    binary="$WORK/slices/$sdk/YXAether.framework/YXAether"
    sdkversion=$(xcrun vtool -show-build "$binary" | awk '$1 == "sdk" { print $2; exit }')
    xcrun vtool -set-build-version "$vplatform" 17.0 "$sdkversion" -replace -output "$binary" "$binary"
    plutil -replace MinimumOSVersion -string 17.0 "$WORK/slices/$sdk/YXAether.framework/Info.plist"
    plutil -replace MinimumOSVersion -string 17.0 "$WORK/slices/$sdk/YXAether.framework/AetherEngine_AetherEngine.bundle/Info.plist"
  fi
  frameworks+=(-framework "$WORK/slices/$sdk/YXAether.framework")
done
xcodebuild -create-xcframework "${frameworks[@]}" -output "$OUTPUT.partial/YXAether.xcframework" > /dev/null
# AetherEngine's FFmpeg, exactly as FFmpegBuild publishes it (prebuilt, LGPL-2.1; its licences in Vendor/Aether).
for xcframework in "$DERIVED"/SourcePackages/checkouts/FFmpegBuild/Sources/AetherLib*.xcframework; do
  name="$(basename "$xcframework")"
  # Copy only the selected device slice in the custom IPA; the upstream all mode skips visionOS.
  python3 "$COPY_XCFRAMEWORK" "$SLICES" "$xcframework" "$OUTPUT.partial/$name"
  # Package checkouts are read-only; the copies get their Info.plist adjusted below.
  chmod -R u+w "$OUTPUT.partial/$name"
  /usr/libexec/PlistBuddy -c Print "$OUTPUT.partial/$name/Info.plist" > /dev/null
  # FFmpegBuild's iOS and tvOS frameworks declare MinimumOSVersion 26.0, though their binaries need only 16.0. The app
  # runs on 17.0, and App Store processing refuses an embedded framework that claims a newer system than the app
  # (ITMS-90208), so each declares the app's deployment target, as YXAether does, after checking its binary's minos.
  # Device-only mode has no simulator/tvOS directories; do not iterate unmatched globs.
  shopt -s nullglob
  for framework in "$OUTPUT.partial/$name"/ios-*/*.framework "$OUTPUT.partial/$name"/tvos-*/*.framework; do
    binary="$framework/$(plutil -extract CFBundleExecutable raw "$framework/Info.plist")"
    needed="$(xcrun vtool -show-build "$binary" | awk '$1 == "minos" { print $2 }' | sort -V | tail -1)"
    [ -n "$needed" ] && [ "$(printf '%s\n17.0\n' "$needed" | sort -V | tail -1)" = 17.0 ] ||
      { echo "$(basename "$framework") needs ${needed:-an unknown system}, newer than the app's 17.0" >&2; exit 1; }
    plutil -replace MinimumOSVersion -string 17.0 "$framework/Info.plist"
  done
done
# All expected libraries must have valid scope-specific slices before the cache is published.
complete "$OUTPUT.partial" || { echo "AetherEngine frameworks incomplete" >&2; exit 1; }
# END
rm -rf "$OUTPUT"; mv "$OUTPUT.partial" "$OUTPUT"
link
echo "AetherEngine built ($SLICES): $OUTPUT"
