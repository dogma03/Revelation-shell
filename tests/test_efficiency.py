"""Regression tests for the same isolated profiles used in the startup benchmark."""
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))


@unittest.skipUnless(shutil.which("make") and shutil.which("patch"), "make and patch required")
class Upgrade(unittest.TestCase):
    def test_direct_upgrade_twice(self):
        with tempfile.TemporaryDirectory() as folder:
            home = Path(folder)
            env = dict(HOME=folder, XDG_CONFIG_HOME=folder, XDG_STATE_HOME=folder, PATH="/usr/bin:/bin", LANG="C.UTF-8")
            profile = home / "profile"
            shutil.copytree(ROOT / "base", profile)
            (profile / "scripts/keyboard-light.py").unlink()
            # Reconstruct the previous QML, without requiring git or a user profile.
            for name in ("live-effects.patch", "mouse-icon.patch", "control-lab.patch", "system-center.patch", "efficiency.patch"):
                patch = ROOT / "quickshell" / name
                result = subprocess.run(["patch", "--force", "-R", "-p2", "-i", patch], cwd=profile,
                                        env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10)
                self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotIn("property string sampleRequest:", (profile / "Telemetry.qml").read_text())
            helpers = []
            for name, key in (("telemetry", "telemetry"), ("tray-close", "tray_close"),
                              ("clip-entry", "clip"), ("wallpaper-list", "wall_list")):
                binary = home / ("kiroshi-" + name)
                BENCH["stub"](binary)
                helpers.append(f"{key}_binary={binary}")
            for attempt in range(2):
                with self.subTest(attempt=attempt):
                    result = subprocess.run(["make", "install-desktop-widgets", f"config_dir={profile}", *helpers],
                                            cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                            text=True, timeout=15)
                    self.assertEqual(result.returncode, 0, result.stdout)
                    for path in (ROOT / "base").glob("*.qml"):
                        self.assertEqual((profile / path.name).read_bytes(), path.read_bytes(), path.name)
                    for name in ("WidgetFeeds.qml", "MangoTags.qml", "MangoTagRow.qml", "DesktopWidgets.qml",
                                 "WallpaperRhythm.qml", "WallpaperClock.qml",
                                 "MouseCharge.qml", "MouseBatteryLabel.qml", "AsciiPower.qml", "MachineMark.qml", "PanelStack.qml", "PanelCatalog.js",
                                 "BarPointer.qml", "DeviceHeat.qml", "PowerTrial.qml", "ScreenLighting.qml"):
                        self.assertEqual((profile / name).read_bytes(), (ROOT / "quickshell" / name).read_bytes(), name)
                    self.assertEqual((profile / "scripts/keyboard-light.py").read_bytes(),
                                     (ROOT / "base/scripts/keyboard-light.py").read_bytes())
                    self.assertEqual((profile / "vxe.py").read_bytes(), (ROOT / "control/vxe.py").read_bytes())


@unittest.skipUnless(shutil.which("qs"), "Quickshell required")
class Efficiency(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)

    def test_panels_launcher_and_sources(self):
        env, entry = BENCH["stage"](self.home, settings={"panelSpeed": 2, "ioMap": 1, "processes": 4}, count=32)
        # Local stand-ins for the chooser, its thumbnail worker and the setter.
        (self.home / "tile.ppm").write_bytes(b"P6\n4 4\n255\n" + b"\x35\x70\x92" * 16)
        BENCH["stub"](entry.parent / "kiroshi-wallpaper-list", r'''
echo "$2" >> "$HOME/list.log"
case "$2" in
    --cached-thumbnails)
        echo '{"files":["/sample.png"],"previews":{}}'
        while read -r line; do :; done ;;
    --thumbnail) echo "\"$HOME/tile.ppm\"" ;;
    --once) echo '["/other.png"]' ;;
esac''')
        BENCH["stub"](self.home / "bin/bash", r'''
case "$1" in
    */wallpaper-set.sh) echo "$2" >> "$HOME/set.log"; echo "$2" ;;
esac''')
        BENCH["stub"](entry.parent / "kiroshi-telemetry", r'''
echo "telemetry 10 20 56 0 100 -1 -1 -1 0"
while read -r line; do
    echo "$line" >> "$HOME/requests"
    case "$line" in
        sample*) echo "telemetry 32 48 56 0 101 4 3 2 0"
            case "$line" in
                *disk*|*temps*|*net*|*route*) echo 'widgets {"net":[1,2],"disk":[3,4],"temps":[["Tctl",46]],"route":null}' ;;
            esac ;;
        tasks*) echo 'tasks {"apps":[["sample",4.5,512]],"cameras":[]}' ;;
    esac
done''')
        BENCH["stub"](self.home / "bin/ps", '''
for i in 1 2 3 4 5 6 7 8 9 10; do
    echo "  30.0  2.5 example $i"
done''')

        # Expose object identity only in this private copy of the profile.
        def after_id(name, item, fields):
            target = entry.parent / (name + ".qml")
            marker = f"id: {item}\n"
            source = target.read_text()
            self.assertIn(marker, source)
            target.write_text(source.replace(marker, marker + fields + "\n", 1))

        after_id("Launcher", "root", "    property alias testText: input.text")
        after_id("Ui", "ui", "    property var ramCard\n    property var tagIcon\n    property var toastWindow")
        after_id("Toasts", "root", "    Component.onCompleted: Ui.toastWindow = root")
        after_id("Panels", "root", "    property alias testBody: loader.item")
        after_id("DesktopCard", "card", '    Component.onCompleted: if (kind === "ram") Ui.ramCard = card')
        after_id("MangoTagRow", "app", "                    Component.onCompleted: Ui.tagIcon = app")
        scene = entry.read_text().replace("Launcher {}", "Launcher { id: launcher }")
        checks = (ROOT / "tests/check-efficiency.qml").read_text()
        (entry.parent / "EfficiencyCheck.qml").write_text(checks)
        entry.write_text(scene.rsplit("}", 1)[0] +
                         "    EfficiencyCheck { launch: launcher; panelHost: panels; audioHost: audio }\n}\n")
        log = BENCH["run_scene"](env, entry, 18)
        self.assertIn("Shell efficiency checks passed", log)
        self.assertEqual((self.home / "set.log").read_text().splitlines(), ["/other.png"])
        calls = (self.home / "list.log").read_text().splitlines()
        self.assertEqual(calls.count("--cached-thumbnails"), 1)
        self.assertEqual(calls.count("--thumbnail"), 1)
        self.assertEqual(calls.count("--once"), 1)
        requests = (self.home / "requests").read_text().splitlines()
        self.assertIn("sample basic", requests)
        self.assertIn("sample basic net", requests)

    def test_control_navigation_and_drafts(self):
        env, entry = BENCH["stage"](self.home, control=True, count=0)
        env["KIROSHI_SECTION"] = "palettes"
        source = entry.read_text().replace("id: paletteInput", 'id: paletteInput\n                            objectName: "draft"')
        shutil.copyfile(ROOT / "tests/check-control-pages.qml", entry.parent / "PageCheck.qml")
        entry.write_text(source.replace("id: win\n", """id: win
        PageCheck {
            host: win
            navigation: navigate
            view: scroll
            column: contentColumn
        }
""", 1))
        self.assertIn("Control efficiency checks passed", BENCH["run_scene"](env, entry))


if __name__ == "__main__":
    unittest.main()
