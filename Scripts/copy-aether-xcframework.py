#!/usr/bin/env python3
"""Copy only the XCFramework slices needed by the selected Aether build."""
import argparse
import pathlib
import plistlib
import shutil
import stat


def selected_libraries(info, scope):
    entries = info["AvailableLibraries"]
    if scope == "ios":
        chosen = [
            entry for entry in entries
            if entry.get("SupportedPlatform") == "ios"
            and not entry.get("SupportedPlatformVariant")
            and "arm64" in entry.get("SupportedArchitectures", [])
        ]
        if len(chosen) != 1:
            raise ValueError("expected exactly one iOS device ARM64 slice")
        return chosen
    if scope == "all":
        chosen = [entry for entry in entries if entry.get("SupportedPlatform") != "xros"]
        if not chosen:
            raise ValueError("XCFramework has no non-visionOS slices")
        return chosen
    raise ValueError(f"invalid Aether scope: {scope}")


def validate_paths(root, entries):
    identifiers = set()
    for entry in entries:
        identifier = entry["LibraryIdentifier"]
        path = pathlib.PurePosixPath(entry["LibraryPath"])
        if pathlib.PurePosixPath(identifier).name != identifier or identifier in ("", ".", ".."):
            raise ValueError(f"invalid slice identifier: {identifier}")
        if identifier in identifiers or path.is_absolute() or ".." in path.parts:
            raise ValueError(f"invalid slice path: {identifier}/{path}")
        identifiers.add(identifier)
        library = root / identifier / path
        if not library.exists():
            raise ValueError(f"missing slice: {library}")
        if library.suffix == ".framework":
            binaries = [library / library.stem, library / "Versions" / "A" / library.stem]
            if not any(binary.is_file() and binary.stat().st_size > 0 for binary in binaries):
                raise ValueError(f"missing framework binary: {library}")
    return identifiers


def verify(root, scope):
    info = plistlib.loads((root / "Info.plist").read_bytes())
    entries = selected_libraries(info, scope)
    if entries != info["AvailableLibraries"]:
        raise ValueError(f"unexpected slices in {root}")
    validate_paths(root, entries)


def copy_xcframework(source, destination, scope):
    info = plistlib.loads((source / "Info.plist").read_bytes())
    entries = selected_libraries(info, scope)
    keep = validate_paths(source, entries)
    drop = {entry["LibraryIdentifier"] for entry in info["AvailableLibraries"]} - keep

    def ignore(folder, names):
        # Preserve root metadata, licences and the selected libraries, but not unwanted slices.
        return set(names) & drop if pathlib.Path(folder) == source else set()

    shutil.copytree(source, destination, symlinks=True, ignore=ignore)
    plist = destination / "Info.plist"
    plist.chmod(plist.stat().st_mode | stat.S_IWUSR)
    info["AvailableLibraries"] = entries
    plist.write_bytes(plistlib.dumps(info))
    verify(destination, scope)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scope", choices=["ios", "all"])
    parser.add_argument("source", type=pathlib.Path)
    parser.add_argument("destination", type=pathlib.Path, nargs="?")
    args = parser.parse_args()
    source = args.source.resolve()
    if args.destination is None:
        verify(source, args.scope)
    else:
        copy_xcframework(source, args.destination, args.scope)


if __name__ == "__main__":
    main()
