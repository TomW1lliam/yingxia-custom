#!/usr/bin/env python3
"""Manifest for completed device/host runtimes. Verify exact file content before reuse."""
import argparse
import hashlib
import json
from pathlib import Path

MANIFEST = ".custom-runtime-cache.json"


def fingerprint(root: Path) -> dict[str, str]:
    if not root.is_dir():
        raise ValueError(f"Missing runtime directory: {root}")
    result = {}
    for file in sorted(root.rglob("*")):
        relative = file.relative_to(root).as_posix()
        if relative == MANIFEST:
            continue
        if file.is_symlink():
            result[relative] = "link:" + str(file.readlink())
        elif file.is_file():
            with file.open("rb") as source:
                result[relative] = "sha256:" + hashlib.file_digest(source, "sha256").hexdigest()
    if not result:
        raise ValueError(f"Empty runtime: {root}")
    return result


def validate_python(root: Path) -> None:
    required = ("Frameworks/Python.framework/Python", "PythonHost/site-packages/requests/__init__.py",
                "PythonHost/site-packages/lxml/__init__.py", "PythonHost/site-packages/Crypto/__init__.py")
    for name in required:
        path = root / name
        if not path.is_file() or path.stat().st_size == 0:
            raise ValueError(f"Missing or empty Python runtime file: {path}")
    for path in root.rglob("*.fwork"):
        relative = Path(path.read_text().strip())
        if relative.is_absolute() or ".." in relative.parts or not (root / relative).is_file():
            raise ValueError(f"Missing framework for {path}: {relative}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    parser.add_argument("kind", choices=("java", "python"))
    parser.add_argument("roots", nargs="+", type=Path)
    args = parser.parse_args()
    if len(args.roots) != (2 if args.kind == "java" else 1):
        parser.error("Java requires device and host directories; Python requires one device directory")
    if args.kind == "python":
        validate_python(args.roots[0])
    for root in args.roots:
        manifest = root / MANIFEST
        actual = fingerprint(root)
        if args.write:
            manifest.write_text(json.dumps(actual, sort_keys=True), encoding="utf-8")
        elif json.loads(manifest.read_text(encoding="utf-8")) != actual:
            raise ValueError(f"Runtime manifest mismatch: {root}")
    print(f"{args.kind} runtime manifest {'recorded' if args.write else 'verified'}")


if __name__ == "__main__":
    main()
