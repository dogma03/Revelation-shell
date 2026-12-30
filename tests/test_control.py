"""Run the Control components in Quickshell without opening the user's profile."""
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest

TESTS = Path(__file__).resolve().parent


@unittest.skipUnless(shutil.which("qs"), "Quickshell is not installed")
class Control(unittest.TestCase):
    def test_widget_layout_palette_and_transitions(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            shutil.copytree(TESTS.parent / "control", root / "control")
            scripts = root / "scripts"
            scripts.mkdir()
            shutil.copyfile(TESTS.parent / "base/scripts/wallpaper-ascii.py", scripts / "wallpaper-ascii.py")
            shutil.copyfile(TESTS.parent / "quickshell/wallpaper-render.sh", scripts / "wallpaper-render.sh")
            (root / "wall.ppm").write_bytes(b"P6\n300 200\n255\n" + bytes((96, 130, 194)) * 60000)
            scene = root / "check-control.qml"
            shutil.copyfile(TESTS / scene.name, scene)
            settings = root / "kiroshi-control.json"
            settings.write_text(json.dumps({"asciiPanels": False, "other": "unchanged"}))
            wal = root / "wal"
            wal.mkdir()
            (wal / "colors.json").write_text(json.dumps({
                "special": {"background": "#090910", "foreground": "#eeeeee"},
                "colors": {"color4": "#99bbcc", "color8": "#888888"},
            }))
            styles = runpy.run_path(str(scripts / "wallpaper-ascii.py"))["STYLES"]
            env = dict(os.environ, HOME=folder, XDG_RUNTIME_DIR=folder, XDG_CONFIG_HOME=folder,
                       WALLPAPER_STYLES=json.dumps(styles, separators=(",", ":")),
                       XDG_STATE_HOME=folder, XDG_CACHE_HOME=folder, XDG_DATA_HOME=folder,
                       QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", PYWAL_CACHE_DIR=str(wal))
            result = subprocess.run(["qs", "-p", str(scene)], env=env, timeout=15, text=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("Control checks passed", result.stdout)
            self.assertNotRegex(result.stdout, r"ERROR qml|WARN scene|Binding loop|ReferenceError|TypeError")
            data = json.loads(settings.read_text())
            self.assertEqual(data["other"], "unchanged")
            self.assertEqual(data["artPlanet"], 2)
            self.assertLess(data["widgetOrder"].index("artPlanet"), data["widgetOrder"].index("moon"))


if __name__ == "__main__":
    unittest.main()
