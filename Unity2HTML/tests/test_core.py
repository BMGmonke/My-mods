import tempfile
import unittest
import zipfile
from pathlib import Path

from unity2html.apk import extract_apk
from unity2html.assets import inventory
from unity2html.detect import detect
from unity2html.tools import find_unity_project, recover_scripts


class Unity2HTMLTests(unittest.TestCase):
    def test_safe_apk_extraction_and_inventory(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            apk = base / "fixture.apk"
            with zipfile.ZipFile(apk, "w") as archive:
                archive.writestr("assets/bin/Data/Managed/Assembly-CSharp.dll", b"fake dll")
                archive.writestr("assets/bin/Data/globalgamemanagers", b"Unity 2021.3.12f1")
                archive.writestr("lib/arm64-v8a/libil2cpp.so", b"native")
                archive.writestr("assets/bin/Data/Resources/icon.png", b"png")
                archive.writestr("../escape.txt", b"should not escape")
                archive.writestr(r"assets\\normalized\\safe.txt", b"safe")

            output = base / "out"
            extract_apk(apk, output)
            self.assertFalse((base / "escape.txt").exists())
            self.assertTrue((output / "assets/normalized/safe.txt").is_file())

            info = detect(output)
            self.assertEqual(info["backend"], "IL2CPP")
            self.assertEqual(info["unity_version"], "2021.3.12f1")
            assets = inventory(output)
            self.assertTrue(any(path.endswith("icon.png") for path in assets["textures"]))

    def test_finds_reconstructed_unity_project(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "assetripper-export"
            project = root / "ExportedProject"
            (project / "Assets").mkdir(parents=True)
            (project / "ProjectSettings").mkdir()
            self.assertEqual(find_unity_project(root), project.resolve())
            self.assertIsNone(find_unity_project(Path(tmp) / "empty"))

    def test_rejects_non_apk_and_invalid_size_limit(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            not_apk = base / "input.txt"
            not_apk.write_text("not an apk")
            with self.assertRaises(ValueError):
                extract_apk(not_apk, base / "out")
            apk = base / "valid.apk"
            with zipfile.ZipFile(apk, "w") as archive:
                archive.writestr("ok.txt", "ok")
            with self.assertRaises(ValueError):
                extract_apk(apk, base / "out2", 0)

    def test_il2cpp_recovery_inputs_are_copied(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            source = base / "apk"
            (source / "assets/bin/Data").mkdir(parents=True)
            (source / "lib/arm64-v8a").mkdir(parents=True)
            (source / "assets/bin/Data/global-metadata.dat").write_bytes(b"metadata")
            (source / "lib/arm64-v8a/libil2cpp.so").write_bytes(b"binary")
            result = recover_scripts(source, base / "recovered", "IL2CPP")
            self.assertEqual(len(result["metadata_copied"]), 1)
            self.assertEqual(len(result["native_libraries_copied"]), 1)
            self.assertTrue(Path(result["metadata_copied"][0]).is_file())
            self.assertTrue(Path(result["native_libraries_copied"][0]).is_file())


if __name__ == "__main__":
    unittest.main()
