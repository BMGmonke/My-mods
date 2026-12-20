import tempfile
import unittest
import zipfile
from pathlib import Path

from unity2html.apk import extract_apk
from unity2html.assets import inventory
from unity2html.detect import detect

class Unity2HTMLTests(unittest.TestCase):
    def test_safe_apk_extraction_and_inventory(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            apk = base / "fixture.apk"
            with zipfile.ZipFile(apk, "w") as z:
                z.writestr("assets/bin/Data/Managed/Assembly-CSharp.dll", b"fake dll")
                z.writestr("assets/bin/Data/globalgamemanagers", b"Unity 2021.3.12f1")
                z.writestr("lib/arm64-v8a/libil2cpp.so", b"native")
                z.writestr("assets/bin/Data/Resources/icon.png", b"png")
                z.writestr("../escape.txt", b"should not escape")
            out = base / "out"
            extract_apk(apk, out)
            self.assertFalse((base / "escape.txt").exists())
            info = detect(out)
            self.assertEqual(info["backend"], "IL2CPP")
            self.assertEqual(info["unity_version"], "2021.3.12f1")
            assets = inventory(out)
            self.assertTrue(any(x.endswith("icon.png") for x in assets["textures"]))

if __name__ == "__main__":
    unittest.main()
