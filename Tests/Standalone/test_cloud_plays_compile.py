#!/usr/bin/env python3
"""Compile the actual CloudFilesDrive.plays body before expensive Apple native builds.

The isolated harness supplies minimal stand-ins for unrelated modules, so a
Swift return/control-flow regression is caught on the existing Linux preflight.
This is not a substitute for compiling TVCore or exercising real video sources.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
source = (root / "Sources/TVCore/CloudFiles.swift").read_text(encoding="utf-8")
start = source.index("    public func plays(_ file: CloudFile) -> Bool {")
end = source.index("\n    /// The folder browsing starts in.", start)
method = source[start:end]
harness = r'''
import Foundation
public struct AListServer: Equatable { let isWebDAV: Bool }
public struct LocalFolder: Equatable {}
public struct CloudFile {
    enum Kind { case video, audio, other }
    let name: String
    let kind: Kind
    var isPlayable: Bool { kind == .video || kind == .audio }
    static func playsNatively(_ name: String) -> Bool {
        ["mp4", "m3u8", "mp3"].contains((name as NSString).pathExtension.lowercased())
    }
    static func playsOriginal(_ name: String) -> Bool {
        playsNatively(name) || (name as NSString).pathExtension.lowercased() == "mkv"
    }
}
public enum CloudFilesDrive: Equatable {
    case quark, uc, pan115, baidu, tianyi, pan123, guangya, yun139, aliyun, xunlei
    case alist(AListServer), local(LocalFolder)
''' + method + r'''
}
let pointer = CloudFile(name: "movie.strm", kind: .video)
let hls = CloudFile(name: "playlist.M3U8", kind: .video)
let video = CloudFile(name: "movie.mkv", kind: .video)
let audio = CloudFile(name: "track.mp3", kind: .audio)
let other = CloudFile(name: "note.txt", kind: .other)
precondition(CloudFilesDrive.alist(AListServer(isWebDAV: true)).plays(pointer))
precondition(!CloudFilesDrive.alist(AListServer(isWebDAV: false)).plays(pointer))
precondition(!CloudFilesDrive.quark.plays(pointer))
precondition(!CloudFilesDrive.local(LocalFolder()).plays(hls))
precondition(!CloudFilesDrive.pan115.plays(hls))
precondition(CloudFilesDrive.alist(AListServer(isWebDAV: true)).plays(hls))
precondition(CloudFilesDrive.local(LocalFolder()).plays(video))
precondition(CloudFilesDrive.quark.plays(audio))
precondition(!CloudFilesDrive.baidu.plays(other))
print("CloudFilesDrive.plays: Swift compile and 9 routing checks passed")
'''
with tempfile.TemporaryDirectory(prefix="yingxia-cloud-plays-") as d:
    swift = Path(d) / "main.swift"
    binary = Path(d) / "check"
    swift.write_text(harness, encoding="utf-8")
    subprocess.run(["swiftc", "-swift-version", "6", str(swift), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
