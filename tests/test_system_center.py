"""Run edits, simulated managers and offscreen Qt scenes with private XDG roots."""
import importlib.util
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))


def module(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "control" / (name + ".py"))
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


class Session(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        env = dict(HOME=temp.name, XDG_CONFIG_HOME=temp.name, XDG_CONFIG_DIRS=str(self.home / "system"),
                   XDG_DATA_HOME=str(self.home / "data"), XDG_DATA_DIRS=str(self.home / "share"),
                   XDG_STATE_HOME=str(self.home / "state"), PATH=temp.name)
        change = patch.dict(os.environ, env, clear=True)
        change.start()
        self.addCleanup(change.stop)
        self.session = module("session")
        self.conf = self.home / "mango/config.conf"
        self.conf.parent.mkdir()
        self.conf.write_bytes(b"  bind =ctrl+super,r,spawn,kitty --title 'a,b'\r\n"
                              b"bindnc=NONE,F4,spawn,capture\r\nbindrc=NONE,F4,spawn,end\r\n"
                              b"exec_once=app --quiet\r\nexec_once=/usr/bin/swayidle -w\r\n"
                              b"exec_once=qs -c kiroshi\r\nsource=other.conf")
        (self.conf.parent / "other.conf").write_text("bind=super+alt,T,spawn,extra\nsource=config.conf\n")
        self.initial = self.conf.read_bytes()
        self.revision = self.session.run({})["revision"]

    def run_edit(self, action, **kwargs):
        return self.session.run(dict(action=action, revision=self.revision, **kwargs))

    def test_roundtrip_preserves_commands_comments_flags_and_crlf(self):
        self.conf.chmod(0o640)
        data = self.run_edit("move", line=0, mods="shift+control", key="f10")
        self.assertEqual(self.conf.read_bytes(), self.initial.replace(b"ctrl+super,r,", b"CTRL+SHIFT,F10,"))
        self.assertEqual(self.conf.stat().st_mode & 0o777, 0o640)
        self.assertEqual((self.session.STATE / "last-session-edit.json").stat().st_mode & 0o777, 0o600)
        self.run_edit("undo", undo=data["undo"])
        self.assertEqual(self.conf.read_bytes(), self.initial)
        self.run_edit("move", line=1, mods="ALT", key="F9")
        self.assertEqual(self.conf.read_bytes(), self.initial.replace(b"NONE,F4,", b"ALT,F9,"))

    def test_included_conflict_and_unknown_values_are_not_written(self):
        data = self.session.run({})
        self.assertFalse(data["partial"])
        self.assertTrue(data["bindings"][-1]["readOnly"])
        self.assertEqual(data["bindings"][0]["mods"], "SUPER+CTRL")
        for mods, key, error in [("alt+SUPER", "t", "conflict"), ("CTRL", "X,Y", "invalid"),
                                 ("Ctrl", "R\nexec_once=app", "invalid"), ("META", "X", "invalid")]:
            with self.subTest(mods=mods, key=key), self.assertRaisesRegex(self.session.Problem, error):
                self.run_edit("move", line=0, mods=mods, key=key)
        with self.assertRaisesRegex(self.session.Problem, "invalid"):
            self.run_edit("bind", preset="spawn,run", mods="CTRL", key="Y")
        self.assertEqual(self.conf.read_bytes(), self.initial)

    def test_external_mouse_native_setting_roundtrip_and_live_apply(self):
        with patch.dict(os.environ, {"MANGO_INSTANCE_SIGNATURE":"fake"}), \
                patch.object(self.session.subprocess, "run") as send:
            send.return_value.returncode = 0
            send.return_value.stdout = b'{"success":true}'
            state = self.session.run({"action":"readTouchpad"})
            self.assertFalse(state["enabled"])
            self.assertEqual(self.initial, self.conf.read_bytes())
            data = self.run_edit("setTouchpad", enabled=True)
            self.assertTrue(data["enabled"] and data["sent"])
            self.assertEqual(self.conf.read_bytes(), b"# Revelation external mouse\r\ntrackpad_send_events_mode=2\r\n"+self.initial)
            self.assertEqual(send.call_args.args[0], ["mmsg", "dispatch", "setoption,trackpad_send_events_mode,2"])
            with self.assertRaisesRegex(self.session.Problem,"changed"):
                self.run_edit("setTouchpad",enabled=False)
            self.session.run(dict(action="setTouchpad",revision=data["revision"],enabled=False))
            self.assertEqual(self.initial, self.conf.read_bytes())
            self.assertEqual(send.call_args.args[0][-1], "setoption,trackpad_send_events_mode,0")
            self.assertEqual(send.call_count,2)

    def test_preserve_manual_trackpad_settings_and_includes(self):
        original = b"disable_trackpad=0\n  trackpad_send_events_mode = 0  # custom"
        self.conf.write_bytes(original)
        def switch(enable):
            state = self.session.run({"action":"readTouchpad"})
            return self.session.run(dict(action="setTouchpad",revision=state["revision"],enabled=enable))
        with self.assertRaisesRegex(self.session.Problem,"invalid"):
            switch("2")
        switch(True)
        self.assertEqual(self.conf.read_bytes(),original.replace(b"= 0",b"= 2"))
        switch(False)
        self.assertEqual(self.conf.read_bytes(),original)
        for data in (b"disable_trackpad=1", b"trackpad_send_events_mode=1", b"source=other.conf"):
            self.conf.write_bytes(data)
            (self.conf.parent/"other.conf").write_text("trackpad_send_events_mode=0\n")
            with self.assertRaisesRegex(self.session.Problem,"disabled|readonly"):
                switch(True)
            self.assertEqual(self.conf.read_bytes(),data)

    def test_remove_only_owned_additions(self):
        with self.assertRaisesRegex(self.session.Problem, "readonly"):
            self.run_edit("removeShortcut", line=0)
        with self.assertRaisesRegex(self.session.Problem, "readonly"):
            self.run_edit("removeStartup", line=3)
        data = self.run_edit("bind", mods="SUPER", key="B", preset="launcher")
        self.revision = data["revision"]
        item = next(row for row in data["bindings"] if row["owned"])
        data = self.run_edit("move", line=item["line"], mods="CTRL", key="J")
        self.revision = data["revision"]
        self.run_edit("removeShortcut", line=item["line"])
        self.assertEqual(self.conf.read_bytes(), self.initial+b"\r\n")

    def test_rejects_stale_main_includes_and_undo(self):
        (self.conf.parent / "other.conf").unlink()
        with self.assertRaisesRegex(self.session.Problem, "changed"):
            self.run_edit("toggle", line=3)
        current = self.session.run({})
        self.assertTrue(current["partial"])
        self.revision = current["revision"]
        data = self.run_edit("bind", preset="launcher", mods="SUPER", key="space")
        self.assertIn(b"other.conf\r\n# Revelation shortcut launcher\r\nbind=SUPER,space,spawn,qs ", self.conf.read_bytes())
        changed = self.conf.read_bytes() + b"# new edit"
        self.conf.write_bytes(changed)
        self.assertFalse(self.session.run({})["undo"])
        with self.assertRaisesRegex(self.session.Problem, "changed"):
            self.run_edit("undo", undo=data["undo"])
        self.assertEqual(self.conf.read_bytes(), changed)

    def test_protect_startup_and_toggle_normal_program(self):
        for number in [4, 5, 999]:
            with self.assertRaisesRegex(self.session.Problem, "readonly"):
                self.run_edit("toggle", line=number)
        data = self.run_edit("toggle", line=3)
        self.assertFalse(data["startup"][0]["enabled"])
        self.revision = data["revision"]
        self.run_edit("toggle", line=3)
        self.assertEqual(self.conf.read_bytes(), self.initial)

    def test_only_installed_desktop_ids_are_accepted(self):
        apps = self.home / "data/applications"
        apps.mkdir(parents=True)
        entry = "[Desktop Entry]\nName=Desk\nName[ru]=Стол\nExec=/bin/app %U\n"
        (apps / "good.desktop").write_text(entry)
        (apps / "bad;command.desktop").write_text(entry)
        (apps / "hide.desktop").write_text(entry + "Hidden=true\n")
        self.assertEqual(self.session.run({"apps": True})["apps"], [{"id": "good.desktop", "name": "Desk", "ru": "Стол"}])
        with self.assertRaisesRegex(self.session.Problem, "gtk"):
            self.run_edit("add", app="good.desktop")
        BENCH["stub"](self.home / "gtk-launch", "exit 1")
        with self.assertRaisesRegex(self.session.Problem, "invalid"):
            self.run_edit("add", app="bad;command.desktop")
        data = self.run_edit("add", app="good.desktop")
        self.assertTrue(self.conf.read_bytes().endswith(b"exec_once=gtk-launch good.desktop\r\n"))
        self.revision = data["revision"]
        with self.assertRaisesRegex(self.session.Problem, "duplicate"):
            self.run_edit("add", app="good.desktop")
        self.run_edit("removeStartup", line=data["startup"][-1]["line"])
        self.assertNotIn("good.desktop", self.conf.read_text())

    def test_xdg_system_override_and_undo(self):
        system = self.home / "system/autostart/app.desktop"
        user = self.home / "autostart/app.desktop"
        system.parent.mkdir(parents=True)
        text = "[Desktop Entry]\nName=App\nExec=/bin/app\n[Desktop Action A]\nHidden=false\n"
        system.write_text(text)
        (system.parent / "private.desktop").write_text("[Desktop Entry]\nExec=other\nOnlyShowIn=Other;\n")
        items = self.session.run({})["xdg"]
        self.assertEqual(len(items), 1)
        request = {"action": "xdg", "id": items[0]["id"], "revision": items[0]["revision"]}
        state = self.session.run(request)
        self.assertFalse(state["xdg"][0]["enabled"])
        self.assertEqual(system.read_text(), text)
        self.assertEqual(user.read_text(), text.replace("[Desktop Entry]\n", "[Desktop Entry]\nHidden=true\n"))
        with self.assertRaisesRegex(self.session.Problem, "changed"):
            self.session.run(request)
        self.run_edit("undo", undo=state["undo"])
        self.assertFalse(user.exists())
        self.assertTrue(self.session.run({})["xdg"][0]["enabled"])

    def test_missing_config_stays_missing_and_read_only(self):
        self.conf.unlink()
        self.assertFalse(self.session.run({})["revision"])
        self.assertFalse(self.session.STATE.exists())
        with self.assertRaisesRegex(self.session.Problem, "missing"):
            self.run_edit("toggle", line=3)
        self.assertFalse(self.conf.exists())


class SystemData(unittest.TestCase):
    def test_boot_timing_and_partial_reports(self):
        boot = module("boot")
        self.assertEqual(boot.times("Startup finished in 5.123s (firmware) + 4s (userspace) = 9.123s\n"),
                         dict(firmware=5123, userspace=4000, total=9123))
        self.assertEqual(boot.times("Startup finished in 1min 1.2s."), dict(total=61200))
        self.assertEqual(boot.slow_units("  6ms a.service\n +invalid\n 1min 2.350s b.service\n  54us dev.mount\n"),
                         [dict(unit="b.service", ms=62350), dict(unit="a.service", ms=6), dict(unit="dev.mount", ms=.054)])
        chain = boot.chain("graphical.target @1min 2s\n  └─user.service @1.1s +600ms\n")
        self.assertEqual(chain[1], dict(unit="user.service", ms=600, at=1100))
        with patch.object(boot.subprocess, "run", side_effect=[FileNotFoundError(),
                subprocess.CompletedProcess([], 0, " 2s test.service\n"), subprocess.TimeoutExpired([], 1)]) as call:
            result = boot.report(True)
            self.assertEqual(result["slow"][0]["ms"], 2000)
            self.assertTrue(result["ok"])
            self.assertIn("--user", call.call_args.args[0])

    def test_background_groups_cpu_and_pid_reuse(self):
        bg = module("background")
        apps = bg.catalog([dict(command="env LANG=C /opt/chat/chat %U", id="net.app.Chat.desktop",
                                wm="ChatApp", name="Chat", ru="Чат")])
        rows = [dict(pid=pid, start=pid, born=1000, cpu=2*bg.CLOCK, rss=1000, exe="chat", comm="chat")
                for pid in (20, 21)]
        last = {(20, 20): bg.CLOCK, (21, 21): 0}
        closed = [{"pid": 20, "app": "ChatApp", "at": 2000}]
        result = bg.summarize(apps, rows, [], closed, last, 3)
        self.assertEqual(len(result), 1)
        self.assertEqual(result[0], dict(name="Chat", ru="Чат", pid=20, count=2, at=2000, rss=2000, cpu=100))
        approximate = bg.summarize(apps, rows, [], [dict(pid=0, app="net.app.Chat", at=2000)], last, 3)
        self.assertEqual(approximate[0]["at"], 0)
        self.assertEqual(approximate[0]["matchedAt"], 2000)
        for opened in [[dict(pid=0, app="net.app.Chat")], [dict(pid=21, app="")]]:
            self.assertFalse(bg.summarize(apps, rows, opened, closed, last, 3))
        rows[0].update(start=900, born=4000)
        result = bg.summarize(apps, rows[:1], [], closed, last, 3)[0]
        self.assertEqual(result["at"], 0)
        self.assertIsNone(result["cpu"])
        self.assertFalse(bg.summarize({}, rows, [], closed, last, 3))

    def test_background_minimized_other_display_and_missing_window_data(self):
        bg = module("background")
        with patch.object(bg, "run_json", side_effect=[None, {"clients": [
                {"monitor": "HDMI-A-2", "app_id": "test", "pid": 77, "is_minimized": True}]}]):
            self.assertEqual(bg.windows(True), ([dict(app="test", pid=77)], [], False))
        with patch.object(bg, "run_json", return_value={"error": "unavailable"}), self.assertRaises(ValueError):
            bg.windows(False)

    def test_proc_stat_spaces_parentheses_and_gone_processes(self):
        bg = module("background")
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "uptime").write_text("5000.11 3210")
            (root / "123").mkdir()
            (root / "124").mkdir()
            fields = ["S"] + ["0"]*21
            fields[11], fields[12], fields[19], fields[21] = "3", "7", "400", "4000"
            (root / "123/stat").write_text("123 (fake ) app) " + " ".join(fields))
            rows = bg.processes(root)
            self.assertEqual(len(rows), 1)
            self.assertEqual(rows[0]["comm"], "fake ) app")
            self.assertEqual(rows[0]["rss"], bg.PAGE*4000)
            self.assertEqual(rows[0]["cpu"], 10)

    def test_backup_rejects_commands_and_does_not_opt_in_to_tracking(self):
        backup = module("backup")
        backup.validate({"appearance": {"barMouse": {"volume": {"middle": "mic", "up": "off"}}},
                         "power": {"ssdLimit": 70, "thermalAlerts": False}})
        for entry in [{"clock": {"up": "spawn,cmd"}}, {"extra": {"left": "off"}}, {"tray": {"side": "power"}}]:
            with self.assertRaises(ValueError):
                backup.validate({"appearance": {"barMouse": entry}})
        for key, value in (("ssdLimit", True), ("gpuLimit", 111), ("backgroundTracking", True), ("thermalMonitoring", True)):
            with self.assertRaises(ValueError):
                backup.validate({"power": {key: value}})


@unittest.skipUnless(shutil.which("qs"), "Quickshell required")
class Scenes(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)

    def test_tracking_alarms_and_power_measurements(self):
        env, entry = BENCH["stage"](self.home, count=0)
        shutil.copyfile(ROOT / "tests/check-power-and-heat.qml", entry)
        self.assertIn("Power and temperature checks passed", BENCH["run_scene"](env, entry))

    def test_shell_endpoints_with_window_feed_and_worker(self):
        env, entry = BENCH["stage"](self.home, count=0, settings={
            "thermalMonitoring": True, "thermalAlerts": True, "backgroundTracking": True,
            "barMouse": {"clock": {"right": "system", "middle": "off"}}
        })
        stub = BENCH["stub"]
        stub(self.home/"bin/notify-send", 'echo "$*" >>"$HOME/notified"')
        stub(self.home/"bin/mmsg", """
if test "$1 $2" = "watch all-clients"; then
    echo '[{"id":7,"monitor":"HDMI-A-2","appid":"net.example.Chat","pid":55,"title":"PRIVATE"}]'
    /usr/bin/sleep 0.12
    echo '[]'
    exec /usr/bin/sleep 5
fi""")
        stub(entry.parent/"kiroshi-telemetry", """
sample() { echo 'telemetry 15 47 59 0 555 -1 -1 -1 1 11.4 46.2 Discharging 95 40 90 99 Wh 0'; }
sample
while read -r line; do
    echo "$line" >> "$HOME/requests"
    case "$line" in
        sample*) sample ;;
        thermal) echo 'thermal [{"id":"dev","label":"nvme","kind":"ssd","c":73}]' ;;
    esac
done""")
        # Call the live IpcHandler methods directly. Unit tests must work
        # without a compositor, DBus or permission to bind a local socket.
        tool = entry.parent / "ToolWindows.qml"
        tool.write_text(tool.read_text().replace("    IpcHandler {", """
    Timer {
        interval: 550
        running: true
        function check(value, name) { if (!value) throw new Error(name) }
        onTriggered: {
            try {
                const heat = JSON.parse(api.temperatures())
                check(heat.devices[0].c === 73 && heat.devices[0].points.length === 1, "thermal response")
                const events = api.recentApps()
                check(JSON.parse(events).closed[0].pid === 55 && !events.includes("PRIVATE"),"window feed")
                const status = JSON.parse(api.comparison("startA60"))
                check(status.available && status.running === "A","begin measurement")
                api.lockChanged(true)
                check(api.recentApps() === "null","private activity")
                check(JSON.parse(api.comparison("status")).error === "locked","interrupt measurement")
                console.log("System endpoints passed")
            } finally { Qt.quit() }
        }
    }
    IpcHandler {
        id: api""", 1))
        self.assertIn("System endpoints passed", BENCH["run_scene"](env, entry))
        self.assertEqual((self.home / "notified").read_text().count("73"), 1)
        self.assertEqual((self.home / "requests").read_text().splitlines().count("thermal"), 1)

    def test_system_center_controls(self):
        env, entry = BENCH["stage"](self.home, control=True, count=3)
        env.update(KIROSHI_SECTION="shortcuts", XDG_CONFIG_DIRS=str(self.home / "etc"))
        folder = self.home / "bin"
        (folder / "python3").unlink()
        (folder / "python3").symlink_to(sys.executable)
        for module_name in ["session.py", "boot.py", "background.py"]:
            shutil.copyfile(ROOT / "control" / module_name, entry.parent / module_name)
        config = self.home / "mango/config.conf"
        config.parent.mkdir()
        config.write_text("bind=SUPER,r,spawn,demo\nbind=super,T,spawn,other\nexec_once=swayidle -w\n")
        BENCH["stub"](folder/"gtk-launch", "exit 1")
        BENCH["stub"](folder/"systemd-analyze", """
case "$*" in
    *critical*) echo "graphical.target @6.2s"; echo " └─test.service @2s +3.250s" ;;
    *blame*) echo " 3.250s test.service"; echo " 2.75s app-test@autostart.service" ;;
    *) echo "Startup finished in 1s (kernel) + 5s (userspace) = 6s" ;;
esac""")
        BENCH["stub"](folder/"mmsg", """echo '[]'""")
        BENCH["stub"](folder/"qs", """
case "$*" in
    *temperatures) echo '{"connected":true,"devices":[{"kind":"gpu","label":"edge","c":65,"points":[[1,54],[2,65]]},{"kind":"ssd","label":"nvme","c":42,"points":[[1,42]]}]}' ;;
    *recentApps) echo '{"open":[],"closed":[]}' ;;
    *comparison*startB) echo '{"available":true,"watts":6,"running":"B","elapsed":12,"seconds":60}' ;;
    *comparison*) echo '{"available":true,"watts":6,"a":{"seconds":60,"watts":8,"count":13,"settings":{"mode":"eco","widgets":["cpu"]}},"b":{"seconds":60,"watts":6,"count":13,"settings":{"mode":"eco","widgets":[]}}}' ;;
esac""")
        shutil.copyfile(ROOT/"tests/check-system-center.qml", entry.parent/"CenterCheck.qml")
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        CenterCheck { host: win; navigation: navigate; column: contentColumn }
""", 1))
        self.assertIn("System center checks passed", BENCH["run_scene"](env, entry, 15))
        self.assertTrue(config.read_text().endswith("# Revelation paused: exec_once=gtk-launch app-0.desktop\n"))
        self.assertFalse(json.loads((self.home / "kiroshi-control.json").read_text())["barMouse"])


if __name__ == "__main__":
    unittest.main()
