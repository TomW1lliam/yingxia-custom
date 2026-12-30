#!/usr/bin/env python3
"""Generate a non-distributable static framework with the real iOS app Swift sources.

No Java/Python/Node runtime or release key vault is embedded. TVCore uses its actual
iOS Swift package and native media frameworks, so Swift names/types are checked
against the same modules and SDK as the real app. This is not an IPA build.
"""
import argparse
import re
from pathlib import Path


def spec(project: str) -> str:
    prefix, separator, _ = project.partition("\npackages:\n")
    if not separator or not prefix.startswith("name: TVBox\n"):
        raise ValueError("Unexpected project.yml header; update semantic preflight")
    if not re.search(r"(?m)^    SWIFT_VERSION: '6.0'$", prefix):
        raise ValueError("Unexpected Swift version; review semantic preflight")
    shared = project.split("\n  SharedApp:\n", 1)[1].split("\n  WidgetExtension:\n", 1)[0]
    if "- path: App\n" not in shared or "- package: TVCore\n" not in shared:
        raise ValueError("SharedApp sources or TVCore dependency changed; review semantic preflight")
    ios = project.split("\n  TVBox-iOS:\n", 1)[1]
    ios = re.split(r"\n  TVBox-[^:\n]+:\n", ios, maxsplit=1)[0]
    sources = ios.split("\n    sources:\n", 1)[1].split("\n    postBuildScripts:\n", 1)[0]
    paths = set(re.findall(r"(?m)^      - path: (.+)$", sources))
    expected = {"Runtime/AppleRuntime/Native/AppleRuntime.m", "Runtime/AppleRuntime/Native/ApplePython.c",
                "Config/iOS/Assets.xcassets", "Config/AppIcons.xcassets", "Config/iOS/PrivacyInfo.xcprivacy"}
    if paths != expected:
        raise ValueError(f"iOS target source list changed: {paths ^ expected}; review semantic preflight")
    return prefix.replace("name: TVBox\n", "name: TVBoxSemanticPreflight\n", 1) + """
packages:
  TVCore:
    path: Packages/TVCore
targets:
  TVBox-iOS-Semantic:
    type: framework.static
    platform: iOS
    sources:
      - path: App
      - path: Config/iOS/Assets.xcassets
      - path: Config/AppIcons.xcassets
      - path: Config/iOS/PrivacyInfo.xcprivacy
        buildPhase: resources
      - path: website/public/releases.json
        buildPhase: resources
    dependencies:
      - package: TVCore
    settings:
      base:
        PRODUCT_NAME: TVBoxSemanticPreflight
        PRODUCT_MODULE_NAME: TVBox_iOS
        PRODUCT_BUNDLE_IDENTIFIER: com.tomw1lliam.yingxiacustom.semantic
        MACH_O_TYPE: staticlib
        GENERATE_INFOPLIST_FILE: YES
        DEFINES_MODULE: YES
        SKIP_INSTALL: YES
        APPLICATION_EXTENSION_API_ONLY: NO
        CODE_SIGNING_ALLOWED: NO
        CODE_SIGNING_REQUIRED: NO
        ARCHS: arm64
        TARGETED_DEVICE_FAMILY: '1,2'
        AETHER_CONDITION_0: NO_AETHER
        SWIFT_ACTIVE_COMPILATION_CONDITIONS: $(inherited) $(AETHER_CONDITION_$(AETHER))
        ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS: YES
        ASSETCATALOG_COMPILER_GENERATE_ASSET_SYMBOLS: YES
schemes:
  TVBox-iOS-Semantic:
    build:
      targets:
        TVBox-iOS-Semantic: all
"""
    

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--project", type=Path, default=Path("project.yml"))
    args = parser.parse_args()
    args.output.write_text(spec(args.project.read_text(encoding="utf-8")), encoding="utf-8")


if __name__ == "__main__":
    main()
