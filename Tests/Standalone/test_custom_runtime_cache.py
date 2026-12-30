"""Portable checks for runtime manifests and the cache phase boundaries."""
import pathlib
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
CHECK = ROOT / "Scripts/check-custom-runtime-cache.py"


class RuntimeCacheTests(unittest.TestCase):
    def invoke(self, *args, ok=True):
        result = subprocess.run([sys.executable, str(CHECK), *map(str, args)], capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, ok, result.stdout + result.stderr)

    def test_java_manifest_detects_missing_or_changed_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            device, host = pathlib.Path(tmp) / "device", pathlib.Path(tmp) / "host"
            device.mkdir()
            host.mkdir()
            (device / "library.a").write_bytes(b"runtime")
            (host / "host.jar").write_bytes(b"host")
            self.invoke("--write", "java", device, host)
            self.invoke("java", device, host)
            (host / "host.jar").write_bytes(b"tampered")
            self.invoke("java", device, host, ok=False)

    def test_python_manifest_requires_dependencies_and_frameworks(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            files = ("Frameworks/Python.framework/Python", "PythonHost/site-packages/requests/__init__.py",
                     "PythonHost/site-packages/lxml/__init__.py", "PythonHost/site-packages/Crypto/__init__.py")
            for relative in files:
                item = root / relative
                item.parent.mkdir(parents=True, exist_ok=True)
                item.write_bytes(b"binary or source")
            reference = root / "PythonHost/module.fwork"
            reference.write_text("Frameworks/Python.framework/Python")
            self.invoke("--write", "python", root)
            self.invoke("python", root)
            reference.write_text("../missing")
            self.invoke("python", root, ok=False)

    def test_cache_boundaries_and_compiler_storage(self):
        workflow = (ROOT / ".github/workflows/custom-ipad.yml").read_text()
        java = workflow.index("Save completed Java runtime immediately")
        python = workflow.index("Save completed Python runtime immediately")
        media = workflow.index("Build or reuse native media dependencies")
        semantic = workflow.index("Compile all app Swift sources against the real iOS SDK")
        app = workflow.index("Compile custom app and verify unsigned device IPA")
        self.assertLess(media, semantic)
        self.assertLess(semantic, java)
        self.assertLess(java, python)
        self.assertLess(python, app)
        self.assertIn("COMPILE_CACHE: '1'", workflow)
        self.assertIn("~/Library/Caches/tvbox-compile-cache", workflow)
        self.assertIn("ipad-java-runtime-v1-", workflow)
        self.assertIn("ipad-python-runtime-v1-", workflow)
        self.assertIn("ipad-swift-cas-v1-", workflow)
        script = (ROOT / "Scripts/build-custom-ipad.sh").read_text()
        self.assertIn('JAVA_RUNTIME_CACHE_HIT', script)
        self.assertIn('PYTHON_RUNTIME_CACHE_HIT', script)
        self.assertIn('valid_java', script)
        self.assertIn('valid_python', script)


if __name__ == "__main__":
    unittest.main()
