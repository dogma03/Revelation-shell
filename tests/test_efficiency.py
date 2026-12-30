"""Regression tests for the same isolated profiles used in the startup benchmark."""
import json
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
            (profile / "scripts/tuf_lamp.py").unlink()
            (profile / "scripts/hi75.py").unlink()
            (profile / "scripts/keyboard_devices.py").unlink()
            gallery = profile / "WallpaperContent.qml"
            custom_gallery = gallery.read_bytes().replace(b"int maxRows: 4", b"int maxRows: 6")
            gallery.write_bytes(custom_gallery)
            # Reconstruct the previous QML, without requiring git or a user profile.
            for name in ("wallpaper-selection.patch", "lean-shell.patch", "live-effects.patch", "mouse-icon.patch",
                         "control-lab.patch", "system-center.patch", "efficiency.patch"):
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
                        expected = custom_gallery if path.name == gallery.name else path.read_bytes()
                        self.assertEqual((profile / path.name).read_bytes(), expected, path.name)
                    for name in ("WidgetFeeds.qml", "MangoTags.qml", "MangoTagRow.qml", "DesktopWidgets.qml",
                                 "WallpaperRhythm.qml", "WallpaperClock.qml", "LidSleep.qml", "SessionHistory.qml", "MonitorCard.qml",
                                 "MouseCharge.qml", "MouseBatteryLabel.qml", "AsciiPower.qml", "MachineMark.qml", "PanelStack.qml", "PanelCatalog.js",
                                 "BarPointer.qml", "DeviceHeat.qml", "PowerTrial.qml", "ScreenLighting.qml", "ScrollStrip.qml",
                                 "Captions.qml", "CaptionOverlay.qml"):
                        self.assertEqual((profile / name).read_bytes(), (ROOT / "quickshell" / name).read_bytes(), name)
                    self.assertEqual((profile / "scripts/keyboard-light.py").read_bytes(),
                                     (ROOT / "base/scripts/keyboard-light.py").read_bytes())
                    self.assertEqual((profile / "scripts/tuf_lamp.py").read_bytes(),
                                     (ROOT / "base/scripts/tuf_lamp.py").read_bytes())
                    self.assertEqual((profile / "scripts/hi75.py").read_bytes(),
                                     (ROOT / "base/scripts/hi75.py").read_bytes())
                    self.assertEqual((profile / "scripts/keyboard_devices.py").read_bytes(),
                                     (ROOT / "base/scripts/keyboard_devices.py").read_bytes())
                    self.assertEqual((profile / "vxe.py").read_bytes(), (ROOT / "control/vxe.py").read_bytes())
                    self.assertEqual((profile / "captions.py").read_bytes(), (ROOT / "control/captions.py").read_bytes())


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

    def control_check(self, scene, section, **settings):
        env, entry = BENCH["stage"](self.home, control=True, count=0, settings=settings)
        env["KIROSHI_SECTION"] = section
        shutil.copyfile(ROOT / "tests" / scene, entry.parent / "PageCheck.qml")
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        PageCheck {
            host: win
            navigation: navigate
            view: scroll
            column: contentColumn
        }
""", 1))
        return BENCH["run_scene"](env, entry)

    def test_control_navigation_and_drafts(self):
        self.assertIn("Control efficiency checks passed", self.control_check("check-control-pages.qml", "palettes"))

    def test_control_viewport_and_font_picker(self):
        log = self.control_check("check-control-viewport.qml", "ascii", keyboardLight=True,
                                 asciiWallpaper=True, interfaceFont="Missing-Test-Font-x1234")
        self.assertIn("Control viewport checks passed", log)

    def test_desktop_surfaces_and_brightness_watcher(self):
        env, entry = BENCH["stage"](self.home, count=0, screen=(1920, 1080))
        panel = entry.parent / "DesktopWidgets.qml"
        panel.write_text(panel.read_text().replace("id: desktop\n",
                         "id: desktop\n    property alias layers: surfaces.instances\n", 1)
                         .replace("    Variants {", "    Variants {\n        id: surfaces", 1))
        (self.home / "brightness").write_text("60")
        (self.home / "max_brightness").write_text("200")
        BENCH["stub"](entry.parent / "kiroshi-telemetry", r'''
while read -r line; do
    case "$line" in
        "backlight on") echo on >> "$HOME/light.log"; echo "backlight test_panel" ;;
        "backlight off") echo off >> "$HOME/light.log"; echo "backlight stale" ;;
    esac
done''')
        shutil.copyfile(ROOT / "tests/check-efficiency-desktop.qml", entry)
        self.assertIn("Desktop surfaces passed", BENCH["run_scene"](env, entry))
        self.assertEqual((self.home / "light.log").read_text().splitlines(), ["on", "off", "on", "off", "on"])

    def test_different_sized_outputs(self):
        env, entry = BENCH["stage"](self.home, count=0, settings={"autoHideBar": True}, screen=(1920, 1080))
        (self.home / "screen.json").write_text(json.dumps({"screens": [
            {"name": "main", "x": 0, "y": 0, "width": 1920, "height": 1080},
            {"name": "aux", "x": 1920, "y": 0, "width": 1024, "height": 667},
        ]}))
        # FloatingWindow needs an explicit virtual position in lieu of the compositor.
        bar = entry.parent / "Bar.qml"
        bar.write_text(bar.read_text().replace("    screen: modelData", """    screen: modelData
    Binding { target: bar.contentItem.Window.window; property: "x"; value: bar.modelData.x }""", 1))
        source = entry.read_text().replace("    Variants {\n        model: WidgetPrefs.",
            "    Variants {\n        id: desktops\n        model: WidgetPrefs.", 1)
        entry.write_text(source.rsplit("}", 1)[0] + """
    Timer {
        property int step: 0
        interval: 200
        running: true
        repeat: true
        function check(ok, label) { if (!ok) { Qt.quit(); throw new Error(label) } }
        function desktop(name) { return desktops.instances.find(x => x.modelData.name === name)?.item }
        onTriggered: {
            check(Ui.barWindows.length === 2 && Ui.barsReady(), "both bars ready")
            const main = desktop("main"), aux = desktop("aux")
            switch (step++) {
            case 0:
                check(main.split && !aux.split && aux.sideColumns > 2, "layout by width")
                WidgetPrefs.coveredOutputs = ["main"]
                break
            case 1:
                check(!main.usesLeft && !main.usesRight && aux.usesLeft && aux.usesRight, "cover one output")
                WidgetPrefs.coveredOutputs = []
                WidgetPrefs.save("monitorWidgets", {aux:{cpu:2, heat:4}})
                break
            case 2:
                check(main.corners[2].includes("cpu") && aux.corners[1].includes("cpu")
                    && aux.corners[3].includes("heat"), "independent layouts")
                WidgetPrefs.save("minimalBar", true)
                break
            case 3:
                check(!desktops.instances.length, "minimal")
                WidgetPrefs.saveValues({minimalBar:false, powerMode:"maximum"})
                break
            case 4:
                check(!desktops.instances.length, "maximum")
                WidgetPrefs.save("powerMode", "balanced")
                break
            case 5:
                check(main.split && !aux.split && aux.corners[1].includes("cpu"), "restore")
                console.log("Two outputs passed")
                Qt.quit()
            }
        }
    }
}
""")
        self.assertIn("Two outputs passed", BENCH["run_scene"](env, entry))

    def test_deferred_tools_and_tray(self):
        env, entry = BENCH["stage"](self.home, count=0)
        # Keep the image worker alive without ever accessing the display.
        BENCH["stub"](self.home / "bin/python3", r'''
case "$2" in
    */screen-tools.py) while read -r line; do :; done ;;
esac''')
        tools = entry.parent / "ToolWindows.qml"
        source = tools.read_text().replace("id: hub\n", """id: hub
    property alias testEditor: editor.item
    property alias testBoard: board.item
    property alias probes: probeList.instances
""", 1)
        for target, name in [('active: ["scan"', "editor"), ("active: hub.mode", "board"),
                             ("model: hub.mode", "probeList")]:
            source = source.replace(target, f"id: {name}\n        {target}", 1)
        tools.write_text(source)
        bar = entry.parent / "Bar.qml"
        source = bar.read_text().replace("id: bar\n", """id: bar
    property var testTray
    property var fakeTray: [{icon:"", status:1, id:"app", title:"Test", menu:null}]
""", 1)
        source = source.replace("SystemTray.items.values.length", "bar.fakeTray.length")
        source = source.replace("parent.visible ? SystemTray.items : null", "parent.visible ? bar.fakeTray : null")
        bar.write_text(source.replace("id: trayItem\n", """id: trayItem
                    Component.onCompleted: bar.testTray = trayItem
                    property alias popup: contextMenu
""", 1))
        shutil.copyfile(ROOT / "tests/check-deferred-tools.qml", entry)
        self.assertIn("Deferred views passed", BENCH["run_scene"](env, entry))


if __name__ == "__main__":
    unittest.main()
