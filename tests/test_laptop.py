"""Isolated lid, CPU wakeup, and system lifetime checks. Never suspend or lock the host."""
import json
from pathlib import Path
import runpy
import shutil
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))
WAKE = runpy.run_path(str(ROOT / "control/wakeups.py"))
BACKUP = runpy.run_path(str(ROOT / "control/backup.py"))


class Sampling(unittest.TestCase):
    def test_thread_counters_and_grouping(self):
        a = ("browser", 104, 104, 80)
        b = ("browser", 105, 112, 90)
        c = ("qs", 140, 140, 91)
        first = {a: (50, 50, 8), b: (55, 90, 2), c: (4, 11, 2)}
        last = {a: (60, 54, 8 + WAKE["HZ"]), b: (85, 95, 7), c: (7, 12, 3)}
        report = WAKE["report"](first, last, 5)
        self.assertTrue(report["direct"])
        self.assertEqual([row["name"] for row in report["rows"]], ["browser", "qs"])
        self.assertEqual(report["rows"][0]["processes"], 2)
        self.assertEqual(report["rows"][0]["rate"], 8)
        self.assertGreater(report["rows"][0]["cpu"], 20)
        last[c] = (None, 12, 3)
        estimate = WAKE["report"](first, last, 5)
        self.assertFalse(estimate["direct"])
        self.assertEqual(estimate["rate"], 2)
        # A disappearing thread or a reset counter cannot produce a positive delta.
        last[b] = (1, 3, 3)
        last[c[:-1] + (99,)] = (999, 888, 200)
        del last[c]
        self.assertEqual(WAKE["report"](first, last, 5)["rate"], 2)
        self.assertFalse(WAKE["report"](first, {}, 5)["ok"])

    def test_proc_formats_and_idle(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            proc = base / "100"
            thread = proc / "task/101"
            thread.mkdir(parents=True)
            (proc / "exe").symlink_to("/usr/bin/firefox")
            (thread / "stat").write_text("101 (weird ) name) S " + "0 " * 10 + "21 9 " + "0 " * 6 + "111\n")
            (thread / "sched").write_text("se.statistics.nr_wakeups   : 35\n"
                                         "se.statistics.nr_wakeups_sync : 6\nnr_voluntary_switches : 32\n")
            key = ("firefox", 100, 101, 111)
            self.assertEqual(WAKE["tasks"](base), {key: (35, 32, 30)})
            (thread / "sched").unlink()
            (thread / "status").write_text("voluntary_ctxt_switches:\t14\nnonvoluntary_ctxt_switches:\t60\n")
            self.assertEqual(WAKE["tasks"](base), {key: (None, 14, 30)})
            (thread / "stat").unlink()
            self.assertFalse(WAKE["tasks"](base))
            state = base / "cpu0/cpuidle/state0"
            state.mkdir(parents=True)
            (state / "usage").write_text("8\n")
            (state / "time").write_text("400000\n")
            after = WAKE["idle_states"](base)
            self.assertEqual(WAKE["idle_report"]({state: (3, 100000)}, after, 1), dict(rate=5, percent=30))
            self.assertIsNone(WAKE["idle_report"]({state: (13, 888888)}, after, 1))
            self.assertIsNone(WAKE["idle_report"]({}, after, 1))

    def test_widget_backup_excludes_observations(self):
        BACKUP["validate"]({"widgets": {"lifetime": 3, "monitorWidgets": {
            "eDP-1": {"lifetime": 4, "widgetOrder": ["lifetime"]}}}})
        with self.assertRaises(ValueError):
            BACKUP["validate"]({"widgets": {"lifetime": [1, 2, 3]}})


@unittest.skipUnless(shutil.which("qs"), "Quickshell needed")
class LaptopScenes(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name)

    def test_lid_events(self):
        env, entry = BENCH["stage"](self.home, count=0, settings={"preventIdle": True, "minimalBar": True})
        commands = self.home / "bin"
        locker = entry.parent / "kiroshi-lock"
        locker.mkdir()
        # All commands are restricted to the scene's temporary PATH.
        BENCH["stub"](locker / "lock", 'echo lock >> "$HOME/actions"')
        BENCH["stub"](commands / "systemctl", 'echo "$*" >> "$HOME/actions"')
        BENCH["stub"](commands / "timeout", 'shift; exec "$@"')
        BENCH["stub"](commands / "qs", """
case "$*" in
   *sessionLock*showSaver)
       echo saver >> "$HOME/actions"
       if [ -f "$HOME/reject" ]; then echo false; else echo true; fi ;;
esac""")
        change = "/org/freedesktop/login1: org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Manager', {'LidClosed': <%s>}, @as [])"
        close = 'echo "' + change % "true" + '"\n'
        opened = 'echo "' + change % "false" + '"\n'
        sleep = 'echo "/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (true,)"\n'
        resume = sleep.replace("true", "false")
        BENCH["stub"](commands / "gdbus", 'echo "$*" > "$HOME/subscription"\n'
                      + close.replace("LidClosed", "Docked") + close.replace("login1.Manager", "wrong")
                      # External display, duplicate lid event. Only one explicit request.
                      + close * 2 + "/bin/sleep 1.15\n" + sleep + opened + resume + "/bin/sleep .2\n"
                      # Native sleep started before the close was delivered.
                      + sleep + close + "/bin/sleep .2\n" + resume + opened + "/bin/sleep .2\n"
                      # Native sleep after the close. Reopening before the timer should also cancel.
                      + close + "/bin/sleep .1\n" + sleep + resume + opened + "/bin/sleep .2\n"
                      + close + opened + "/bin/sleep .2\n"
                      # Refuse to suspend if the lock cannot confirm its secure state.
                      + ': > "$HOME/reject"\n' + close + "/bin/sleep 1.1\n" + opened
                      + 'exec /bin/sleep 8')
        entry.write_text("""import QtQuick
import Quickshell
ShellRoot {
    LidSleep { id: lid }
    Timer {
        interval: 3900; running: true
        onTriggered: {
            if (lid.pending || lid.closed || lid.sleeping) throw new Error("stale sleep")
            WidgetPrefs.save("sleepOnLid",false)
            console.log("Lid checked")
            Qt.quit()
        }
    }
}""")
        self.assertIn("Lid checked", BENCH["run_scene"](env, entry, 7))
        self.assertIn("monitor --system --dest org.freedesktop.login1", (self.home / "subscription").read_text())
        calls = (self.home / "actions").read_text().splitlines()
        self.assertEqual(calls[:3], ["lock", "saver", "--no-ask-password suspend"], calls)
        self.assertEqual(calls.count("--no-ask-password suspend"), 1, calls)
        self.assertEqual(calls.count("lock"), 5, calls)
        self.assertGreaterEqual(calls.count("saver"), 5, calls)
        self.assertEqual(calls[-1], "saver", calls)

    def test_lid_disabled(self):
        env, entry = BENCH["stage"](self.home, count=0, settings={"sleepOnLid": False})
        BENCH["stub"](self.home / "bin/gdbus", 'echo subscribed > "$HOME/unexpected"')
        entry.write_text("""import QtQuick
import Quickshell
ShellRoot {
    LidSleep {}
    Timer { interval: 250; running: true; onTriggered: Qt.quit() }
}""")
        BENCH["run_scene"](env, entry)
        self.assertFalse((self.home / "unexpected").exists())

    def test_saver_after_lid_with_open_prompt(self):
        env, entry = BENCH["stage"](self.home, count=0)
        # Keep the production lock UI and IPC handlers. Neither Wayland locking
        # nor authentication may run during a test.
        for path in (ROOT / "lock").iterdir():
            if path.suffix in (".js", ".qml"):
                shutil.copyfile(path, entry.parent / path.name)
        face = entry.parent / "LockFace.qml"
        face.write_text(face.read_text().replace("id: face", "id: face\n    readonly property int typed: entry.length", 1))
        (entry.parent / "TestPam.qml").write_text("""import QtQuick
QtObject {
    property string config
    property bool active: false
    property bool responseRequired: true
    property string message: "Password"
    signal pamMessage()
    signal completed(int result)
    signal error()
    function start() { active = true; pamMessage(); return true }
    function abort() { active = false }
    function respond(answer) { throw new Error("Unexpected response") }
}""")
        source = entry.read_text().replace("import QtQuick", "import QtQuick\nimport QtTest", 1)
        source = source.replace("PamContext {", "TestPam {")
        source = source.replace("WlSessionLock {", """Scope {
        property bool locked: false
        readonly property bool secure: locked
        signal secureStateChanged()""")
        source = source.replace("WlSessionLockSurface {", """FloatingWindow {
            implicitWidth: 900
            implicitHeight: 560""")
        source = source.replace("LockFace {", "LockFace { id: face")
        source = source.replace("IpcHandler {", "IpcHandler { id: actions")
        source = source.replace("id: app", """id: app
    TestEvent { id: keyboard }
    Timer {
        interval: 250
        repeat: true
        running: true
        property int step: 0
        function check(value, label) { if (!value) throw new Error(label) }
        onTriggered: {
            switch(step++) {
            case 0:
                check(actions.secure() && !app.awake && face.screensaver.visible, "initial saver")
                keyboard.keyRelease(Qt.Key_A,0,0)
                keyboard.keyClick(Qt.Key_WakeUp,0,0)
                check(!app.awake, "ignore wake key and orphan release")
                keyboard.keyClick(Qt.Key_Space,0,0)
                break
            case 1:
                check(app.awake && app.prompting && pam.active && !face.screensaver.visible, "prompt")
                keyboard.keyClick(Qt.Key_B,0,0)
                check(face.typed === 1, "input reached the prompt")
                check(actions.showSaver(), "restore saver")
                check(face.typed === 0 && !pam.active && !app.prompting && !app.awake && face.screensaver.visible, "clear prompt")
                break
            case 2:
                check(actions.secure() && actions.showSaver(), "still locked")
                keyboard.keyClick(Qt.Key_Return,0,0)
                break
            case 3:
                check(app.awake && app.prompting && pam.active && actions.secure(), "new prompt")
                console.log("Locked saver passed")
                Qt.quit()
            }
        }
    }""", 1)
        self.assertNotIn("WlSessionLock", source)
        self.assertNotIn("PamContext {", source)
        entry.write_text(source)
        self.assertIn("Locked saver passed", BENCH["run_scene"](env, entry, 5))

    def test_lifetime(self):
        env, entry = BENCH["stage"](self.home, count=0, settings={"lifetime": 1})
        (entry.parent / "Sys.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
    readonly property QtObject telemetry: QtObject {
        property int uptime: 3600
        readonly property SessionHistory history: SessionHistory {}
    }
}""")
        shutil.copyfile(ROOT / "tests/check-lifetime.qml", entry)
        self.assertIn("Lifetime passed", BENCH["run_scene"](env, entry, 6))

    def test_wakeups_and_controls(self):
        env, entry = BENCH["stage"](self.home, control=True, count=0)
        env["KIROSHI_SECTION"] = "wakeups"
        folder = self.home / "bin"
        BENCH["stub"](folder / "python3", """
case "$*" in
  *wakeups.py*)
    echo "$*" >> "$HOME/calls"
    /bin/sleep .25
    echo '{"ok":true,"apps":2,"direct":false,"rate":17,"idle":{"percent":87.5,"rate":31},"rows":[{"name":"example","count":85,"processes":2,"rate":17,"cpu":2.9}]}' ;;
esac""")
        shutil.copyfile(ROOT / "tests/check-laptop-controls.qml", entry.parent / "LaptopCheck.qml")
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        LaptopCheck { host: win; navigation: navigate; column: contentColumn }
""", 1))
        self.assertIn("Laptop controls passed", BENCH["run_scene"](env, entry, 8))
        calls = (self.home / "calls").read_text().splitlines()
        self.assertEqual(len(calls), 3, calls)
        self.assertTrue(all(command.endswith("wakeups.py 5") for command in calls))
        prefs = json.loads((self.home / "kiroshi-control.json").read_text())
        self.assertFalse(prefs["sleepOnLid"])
        self.assertEqual(prefs["lifetime"], 3)


if __name__ == "__main__":
    unittest.main()
