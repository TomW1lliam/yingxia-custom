#!/usr/bin/env python3
"""Use the real iOS SDK to parse every app/core Swift file and typecheck the previously broken layout.

No Java, Python, FFmpeg, MPV or Aether native build is required.
This is a syntax gate plus focused semantic checking, not a full app typecheck.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], text=True).strip()
swiftc = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--find", "swiftc"], text=True).strip()
flags = ["-swift-version", "6", "-enable-bare-slash-regex", "-target", "arm64-apple-ios17.0", "-sdk", sdk]
files = subprocess.check_output(["git", "ls-files", "-z", "--", "App", "Sources", "Widgets"], cwd=root).decode().split("\0")
files = [p for p in files if p.endswith(".swift")]
assert len(files) > 100, "Unexpectedly few tracked Swift source files"
batch, names = [], set()
def parse_batch(group):
    if group:
        subprocess.run([swiftc, "-frontend", "-parse", *flags, *group], cwd=root, check=True)
for file in files:
    basename = Path(file).name
    if len(batch) >= 35 or basename in names:
        parse_batch(batch)
        batch, names = [], set()
    batch.append(file)
    names.add(basename)
parse_batch(batch)
print(f"iOS SDK parsed {len(files)} tracked Swift source files")

source = (root / "App/SearchHistoryTags.swift").read_text(encoding="utf-8")
start = source.index("private struct SearchTagFlow:")
end = source.rindex("#endif")
with tempfile.TemporaryDirectory(prefix="yingxia-ios-preflight-") as d:
    layout = Path(d) / "SearchTagFlow.swift"
    layout.write_text("import SwiftUI\n" + source[start:end], encoding="utf-8")
    subprocess.run([swiftc, "-typecheck", *flags, str(layout)], cwd=root, check=True)
print("SearchTagFlow passed semantic type checking against the actual iOS SDK")

# UIView itself declares gestureRecognizerShouldBegin. A parse-only check misses the
# missing override, and waiting for all media dependencies to compile wastes a runner.
# Typecheck the actual tab-swipe implementation, not a duplicate approximation.
source = (root / "App/RootView.swift").read_text(encoding="utf-8")
start = source.index("enum IPadPrimarySwipeOrder {")
end = source.index("\n#endif", start)
with tempfile.TemporaryDirectory(prefix="yingxia-ipad-swipe-preflight-") as d:
    swipe = Path(d) / "IPadPrimarySwipe.swift"
    swipe.write_text(
        "import SwiftUI\nimport UIKit\nenum AppSection: Hashable { case home }\n"
        + source[start:end] + "\n", encoding="utf-8"
    )
    subprocess.run([swiftc, "-typecheck", *flags, str(swipe)], cwd=root, check=True)
print("IPadPrimarySwipe passed UIKit gesture override semantic checking")
