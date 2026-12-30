"""Checks for desktop tools that do not need a running compositor."""
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


def module(filename):
    spec = importlib.util.spec_from_file_location(Path(filename).stem, ROOT / filename)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


keys = module("control/brightness-keys.py")
borders = module("base/scripts/mango-borders.py")
stats = module("base/scripts/window-stats.py")
boot = module("base/scripts/ascii-boot.py")
backup = module("control/backup.py")


class ToolKeys(unittest.TestCase):
    def test_keeps_existing_bindings(self):
        for ending in ("\n", "\r\n", ""):
            original = "bind = shift + super, s, spawn, test" + ending
            added, _ = keys.tool_edit(original, "add")
            self.assertEqual(keys.tool_edit(added, "add")[0], added)
            self.assertNotIn("run scan", added)
            self.assertIn("run overview", added)
            self.assertEqual(keys.tool_edit(added, "remove")[0], original)

    def test_screenshot_binding_upgrades_without_displacing_an_existing_key(self):
        previous = keys.tool_binding("S") + keys.tool_binding("W")
        added, _ = keys.tool_edit(previous, "add")
        self.assertEqual(added.count("run edit"), 1)
        self.assertEqual(added.count("run scroll"), 1)
        self.assertEqual(added.count("run captions"), 1)
        self.assertEqual(added.count("run scan"), 1)
        busy = "bind=SUPER+SHIFT,E,spawn,editor\nbind=SHIFT+SUPER,g,spawn,custom\nbind=SUPER+SHIFT,U,spawn,existing\n"
        additions, _ = keys.tool_edit(busy, "add")
        self.assertNotIn("run edit", additions)
        self.assertNotIn("run scroll", additions)
        self.assertNotIn("run captions", additions)
        self.assertEqual(keys.tool_edit(additions,"remove")[0],busy)

    def test_magnifier_is_a_pair(self):
        original = "bindr=Super+Shift,Z,spawn,other\n"
        added, _ = keys.tool_edit(original, "add")
        self.assertNotIn("run hold", added)
        self.assertNotIn("run release", added)
        self.assertEqual(keys.tool_edit(added, "remove")[0], original)

    @unittest.skipUnless(shutil.which("mango"), "MangoWM not available")
    def test_compositor_parser(self):
        with tempfile.TemporaryDirectory() as directory:
            cfg = Path(directory, "keys.conf")
            cfg.write_text(keys.tool_edit("# test\n", "add")[0])
            r = subprocess.run(["mango", "-c", str(cfg), "-p"], timeout=4,
                               env=dict(HOME=directory, XDG_RUNTIME_DIR=directory, LANG="C",
                                        PATH=os.environ["PATH"]),
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            self.assertEqual(r.returncode, 0, r.stdout)
            self.assertNotRegex(r.stdout.lower(), r"conflict|unknown bind flag|invalid binding")


class Frames(unittest.TestCase):
    def test_colors_and_width(self):
        self.assertEqual(borders.style("0", "0.5", "#123abc", "#786eba"),
                         dict(border_px="0", focus_color="0x123abc80", border_color="0x786eba80"))
        self.assertNotIn("border_px", borders.style("-", "1", "#000000", "#999998"))
        for args in (("0", "0", "#000000"), ("13", "1", "#123456"), ("1", "1", "text")):
            with self.assertRaises(ValueError):
                borders.style(*args, "#000000")

    def test_palette_change_does_not_override_manual_style(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "kiroshi-control.json").write_text('{"customBorders":true}')
            (root / "mango-colors.conf").write_text("focus_color=0x000000ff\nborder_color=0xbbbbbbff\n")
            theme = root / "palette.json"
            theme.write_text(json.dumps(dict(ui={"accent":"#fe1234"},
                                             colors={"color4":"#909090","color8":"#123456"})))
            cfg = root / "config.conf"
            cfg.write_text("# border_px=1\nborder_px = 3\nborder_px=6 # local\n")
            with patch.dict(os.environ, MANGO_INSTANCE_SIGNATURE="isolated", KIROSHI_MANGO_CONFIG=str(cfg),
                            XDG_CONFIG_HOME=directory, PYWAL_CACHE_DIR=directory), \
                    patch.object(borders, "dispatch") as dispatch:
                with patch.object(borders.sys, "argv", ["borders", str(theme), "custom:demo"]):
                    borders.main()
                    dispatch.assert_not_called()
                with patch.object(borders.sys, "argv", ["borders", "--restore"]):
                    borders.main()
                    dispatch.assert_called_once_with(dict(border_px="6", focus_color="0xfe1234ff",
                                                         border_color="0x123456ff"))


class WindowReadings(unittest.TestCase):
    @staticmethod
    def line(cpu, start):
        # Fields 3 through 24. Include a closing parenthesis in comm.
        fields = ["S"] + ["0"]*21
        fields[11], fields[12] = str(cpu), "3"
        fields[19], fields[21] = str(start), "1024"
        return "42 (name) with space) " + " ".join(fields)

    def test_process_cpu_memory_and_lifetime(self):
        with patch.object(stats, "TICKS", 100), patch.object(stats, "PAGE_SIZE", 4096):
            first, baseline = stats.read_stats(self.line(10, 500), 100, 7, None)
            self.assertEqual(first, dict(pid=42, cpu=None, seconds=95, memory=4.0))
            second, _ = stats.read_stats(self.line(90, 500), 102, 9, baseline)
            self.assertEqual(second["cpu"], 40.0)
            new, _ = stats.read_stats(self.line(99, 900), 102, 9, baseline)
            self.assertIsNone(new["cpu"])

    def test_missing_process(self):
        with patch.object(stats.sys, "stdin", io.StringIO("47 2147483647\n")), \
                patch.object(stats.sys, "stdout", io.StringIO()) as output:
            stats.main()
            self.assertEqual(json.loads(output.getvalue()), {"id":47,"unavailable":True})


class Options(unittest.TestCase):
    def test_opt_in_and_temporary_settings_not_imported(self):
        saved = dict(customBorders=True, borderWidth=2, borderOpacity=.75, borderCorners="cross",
                     adaptivePalette=True, panelShade=.12, borderInactive="", borderActive="#abc123",
                     pingHost="1.1.1.1")
        backup.validate({"appearance": saved, "power":{"batteryHistory": True},
                         "widgets":dict(topology=1, activity=2, ioMap=4, latency=0),
                         "ascii":dict(systemScan=True, edgeWave=True)})
        for key, value in (("customBorders",1), ("panelShade",.2), ("borderCorners","wrong"),
                           ("borderWidth",-1), ("borderWidth",True), ("borderOpacity",0),
                           ("borderActive","#12"), ("pingHost","-f"), ("presenting",True),
                           ("activityTracking",True), ("pingEnabled",True)):
            with self.assertRaises(ValueError, msg=key):
                backup.validate({"appearance": {key:value}})

    def test_detailed_startup_once_per_session(self):
        with tempfile.TemporaryDirectory() as directory, \
                patch.dict(os.environ, XDG_RUNTIME_DIR=directory), \
                patch.object(boot, "marker", return_value=Path(directory)), \
                patch.object(boot, "system_scan", return_value={"scan":True}):
            for mode, show in [("--scan-preview",True),("--scan-session",True),("--scan-session",False)]:
                with patch.object(boot.sys, "stdout", io.StringIO()) as out:
                    boot.main(mode)
                    self.assertEqual(json.loads(out.getvalue()).get("scan",False), show)


@unittest.skipUnless(shutil.which("qs") and shutil.which("qmltestrunner"), "Quickshell and Qt Test")
class Session(unittest.TestCase):
    def test_history_privacy_idle_and_drag(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ["SessionHistory.qml", "IdlePause.qml", "OverviewGrid.qml", "WindowOps.js",
                         "MangoTags.qml", "WalPalette.qml", "NotificationRules.qml", "WidgetFeeds.qml"]:
                shutil.copy(ROOT / "quickshell" / name, root / name)
            shutil.copy(ROOT / "control/WidgetPrefs.qml", root)
            for name in ["Theme.qml", "Ui.qml", "Notif.qml"]:
                shutil.copy(ROOT / "base" / name, root)
            shutil.copy(ROOT / "tests/check-session.qml", root / "shell.qml")
            (root / "Wallpaper.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { property string savedPreset: "Auto" }\n')
            (root / "Sys.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
    readonly property QtObject media: QtObject { property bool playing: false; property string title: "" }
}
""")
            (root / "Bt.qml").write_text("pragma Singleton\nimport QtQuick\nQtObject { property var devices: [] }\n")
            (root / "kiroshi-control.json").write_text("{}")
            rules = root / "kiroshi/notification-rules.json"
            rules.parent.mkdir()
            previous = '{"name:Kiroshi Shell":"silent","name:another":"history"}'
            rules.write_text(previous)
            # Only this private directory is on PATH. Do not send any ICMP packets.
            ping = root / "ping"
            ping.write_text("""#!/bin/sh
echo "$*" >> "$HOME/pings"
case "$*" in
  *1.1.1.1) echo "64 bytes from 1.1.1.1: icmp_seq=1 ttl=119 time=18.7 ms" ;;
  *) exit 1 ;;
esac
""")
            ping.chmod(0o700)
            fake = root / "mmsg"
            fake.write_text("""#!/bin/sh
echo "$*" >> "$HOME/dispatch"
echo '{"success":true}'
""")
            fake.chmod(0o700)
            env = dict(HOME=tmp, LANG="C.UTF-8", PATH=tmp, XDG_RUNTIME_DIR=tmp, XDG_CONFIG_HOME=tmp,
                       DBUS_SESSION_BUS_ADDRESS="unix:path=" + tmp + "/test-bus",
                       XDG_CACHE_HOME=tmp, XDG_STATE_HOME=tmp, XDG_DATA_HOME=tmp,
                       QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
            result = subprocess.run([shutil.which("qs"), "-p", str(root / "shell.qml")],
                                    env=env, timeout=10, text=True, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("Session checks passed", result.stdout)
            self.assertEqual(rules.read_text(), previous)
            self.assertNotRegex(result.stdout, r"ERROR qml|WARN scene|Binding loop|ReferenceError|TypeError")
            self.assertEqual((root / "dispatch").read_text().splitlines(),
                             ["dispatch tagcrossmon,6,HDMI-A-1 client,42"])
            self.assertEqual((root / "pings").read_text().splitlines(),
                             ["-n -c 1 -W 2 -w 3 " + host for host in ("1.1.1.1", "9.9.9.9")])
