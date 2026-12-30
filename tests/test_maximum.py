"""Maximum saving using a fake panel, lights, OpenRGB worker and polkit responses."""
import importlib.util
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))


def module(name):
    spec = importlib.util.spec_from_file_location(Path(name).stem, ROOT / name)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


display = module("base/scripts/display-rate.py")
backup = module("control/backup.py")


class Maximum(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.panel = dict(name="eDP-1", width=1920, height=1200, current=144000,
                          rates=[48000, 59997, 90000, 120000, 144000])
        self.plan = dict(name="eDP-1", width=1920, height=1200, ac=120000, battery=59997)
        self.devices = {
            "ddcci1": ["backlight", 86, 100],
            "nvidia_wmi_ec_backlight": ["backlight", 200, 200],
            "input1::capslock": ["leds", 1, 1],
            "asus::kbd_backlight": ["leds", 3, 3],
        }
        self.changes = []
        self.modes = []
        self.denied = ""
        self.missing = False
        for mock in [patch.dict(os.environ, XDG_RUNTIME_DIR=tmp.name),
                     patch.object(display, "brightness", self.brightness),
                     patch.object(display, "run", self.randr),
                     patch.object(display, "outputs", return_value=[self.panel])]:
            mock.start()
            self.addCleanup(mock.stop)

    def brightness(self, *args):
        if self.missing:
            raise FileNotFoundError
        if args == ("-m", "-l"):
            return "\n".join(f"{key},{kind},{value},0%,{size}" for key, (kind, value, size) in self.devices.items())
        self.assertEqual(args[:2], ("-q", "-c"))
        self.assertEqual((args[3], args[5]), ("-d", "set"))
        key, value = args[4], int(args[6])
        self.assertEqual(self.devices[key][0], args[2])
        if key == self.denied:
            raise subprocess.CalledProcessError(1, "brightnessctl")
        self.changes.append((key, value))
        self.devices[key][1] = value

    def randr(self, *args):
        if args[0] == "--dryrun":
            self.expected = args[1:]
        else:
            self.assertEqual(args, self.expected)
            self.assertEqual(args[:3], ("--output", "eDP-1", "--mode"))
            self.assertTrue(args[3].startswith("1920x1200@"))
            rate = round(float(args[3].split("@")[1][:-2])*1000)
            self.modes.append(rate)
            self.panel["current"] = rate

    def apply(self, source, plan=None, expect="ok"):
        self.assertEqual(display.main(["apply", json.dumps(plan), source]), {"status": expect})

    def test_roundtrip_without_refresh_plan_and_with_shell_reload(self):
        self.apply("maximum")
        self.assertEqual(self.changes, [("nvidia_wmi_ec_backlight",60), ("asus::kbd_backlight",0)])
        self.assertEqual(self.modes, [59997])
        for name in ("revelation-maximum.json", "revelation-display-rate.json"):
            self.assertEqual((self.home / name).stat().st_mode & 0o777, 0o600)
        self.apply("maximum")
        self.apply("")
        self.apply("")
        self.assertEqual(self.modes, [59997, 144000])
        self.assertEqual(self.changes[2:], [("nvidia_wmi_ec_backlight",200), ("asus::kbd_backlight",3)])
        self.assertFalse(list(self.home.glob("*.json")))

    def test_already_dimmed_and_already_slow_are_never_raised(self):
        self.devices["nvidia_wmi_ec_backlight"][1] = 25
        self.devices["asus::kbd_backlight"][1] = 0
        self.panel["current"] = 48000
        self.apply("maximum")
        self.apply("")
        self.assertFalse(self.changes or self.modes)

    def test_manual_changes_survive_reload_and_exit(self):
        self.apply("maximum", self.plan)
        self.panel["current"] = 90000
        self.devices["nvidia_wmi_ec_backlight"][1] = 88
        self.devices["asus::kbd_backlight"][1] = 1
        self.apply("maximum", self.plan)
        self.apply("ac", self.plan)
        self.assertEqual(self.modes, [59997])
        self.assertEqual(len(self.changes), 2)
        self.assertFalse(list(self.home.glob("*.json")))

    def test_power_source_and_previous_refresh_plan_keep_the_original_mode(self):
        self.apply("ac", self.plan)
        self.apply("maximum", self.plan)
        self.apply("battery", self.plan)
        self.apply("ac", self.plan)
        self.apply("maximum", self.plan)
        self.apply("ac", self.plan)
        self.apply("")
        self.assertEqual(self.modes, [120000,59997,120000,59997,120000,144000])

    def test_display_failure_does_not_prevent_restoring_the_lights(self):
        with patch.object(display, "outputs", side_effect=FileNotFoundError):
            self.apply("maximum", expect="failed")
            self.apply("")
        self.assertEqual(len(self.changes), 4)
        self.assertFalse(self.modes)

    def test_partial_restore_retries_only_the_failed_device(self):
        self.apply("maximum")
        self.denied = "asus::kbd_backlight"
        self.apply("", expect="lights")
        self.assertEqual(self.changes[-1], ("nvidia_wmi_ec_backlight",200))
        self.denied = ""
        self.apply("")
        self.assertEqual(len(self.changes), 4)
        self.assertEqual(self.changes[-1], ("asus::kbd_backlight",3))
        self.assertEqual(self.modes, [59997,144000])

    def test_rejected_brightness_write_does_not_claim_a_later_manual_change(self):
        self.denied = "asus::kbd_backlight"
        self.apply("maximum", expect="lights")
        self.devices["asus::kbd_backlight"][1] = 0
        self.denied = ""
        self.apply("")
        self.assertEqual(self.devices["asus::kbd_backlight"][1], 0)

    def test_invalid_refresh_plan_cannot_leave_the_panel_in_maximum(self):
        invalid = dict(self.plan, ac=72000)
        self.apply("maximum", invalid)
        self.apply("ac", invalid, expect="unsupported")
        self.assertEqual(self.modes, [59997,144000])
        self.assertFalse(list(self.home.glob("*.json")))

    def test_brightness_unavailable_and_no_internal_output(self):
        self.missing = True
        self.apply("maximum", expect="lights")
        self.apply("")
        self.assertEqual(self.modes, [59997,144000])
        self.missing = False
        with patch.object(display, "outputs", return_value=[]):
            self.apply("maximum")
            self.apply("")
        self.assertEqual(self.modes, [59997,144000])

    def test_backup_allows_new_profile_and_optional_panel_row(self):
        for key in ("maximum","ultra","eco","balanced","performance"):
            backup.validate({"power":{"powerMode":key},
                             "appearance":{"panelContents":{"battery":{"order":["profile","charge"],"hidden":["profile"]}}}})
        with self.assertRaises(ValueError):
            backup.validate({"power":{"powerMode":"bogus"}})


@unittest.skipUnless(shutil.which("qs"), "Quickshell required")
class Integration(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)

    def test_session_start_recovers_display_without_a_privileged_request(self):
        env, entry = BENCH["stage"](self.home, count=0, settings={"powerMode":"maximum"})
        calls = self.home / "requests"
        BENCH["stub"](self.home/"bin/control", 'echo "$1" >> "$HOME/requests"')
        BENCH["stub"](self.home/"bin/python3", '''
case "$2" in
    */display-rate.py)
        echo "display-$5" >> "$HOME/requests"
        echo '{"status":"ok"}' ;;
esac''')
        entry.write_text("""import QtQuick
import Quickshell
ShellRoot {
    RefreshPolicy {}
    Timer { interval: 1200; running: true; onTriggered: Qt.quit() }
}""")
        BENCH["run_scene"](env,entry)
        self.assertEqual(calls.read_text().splitlines(), ["display-maximum"])
        # Control changed the mode while the shell was stopped.
        (self.home/"revelation-maximum.json").write_text("{}")
        (self.home/"kiroshi-control.json").write_text('{"powerMode":"balanced"}')
        BENCH["run_scene"](env,entry)
        self.assertEqual(calls.read_text().splitlines(), ["display-maximum","display-"])
        (self.home/"revelation-maximum.json").unlink()
        BENCH["run_scene"](env,entry)
        self.assertEqual(calls.read_text().splitlines(), ["display-maximum","display-"])

    def test_explicit_apply_denial_retry_and_exit(self):
        env, entry = BENCH["stage"](self.home, control=True, count=0,
            settings={"powerMode":"performance", "rotateWallpaper":True, "memoryTracking":True})
        env["KIROSHI_SECTION"] = "performance"
        BENCH["stub"](self.home/"bin/control", '''
case "$1" in
    power-status)
        if [ -f "$HOME/on" ]; then
            echo '{"active":"quiet","targets":{"maximum":"quiet"},"boostEnabled":false,"boostManaged":true,"maximumManaged":true,"eppTotal":16,"eppSaving":16}'
        else
            echo '{"active":"performance","targets":{"maximum":"quiet"},"boostEnabled":true,"boostManaged":false,"maximumManaged":false,"eppTotal":16,"eppSaving":0}'
        fi ;;
    power-mode)
        echo "$2" >> "$HOME/requests"
        if [ ! -f "$HOME/denied-$2" ]; then
            : > "$HOME/denied-$2"
            exit 1
        elif [ "$2" = maximum ]; then
            : > "$HOME/on"
        else
            /usr/bin/rm -f "$HOME/on"
        fi ;;
esac''')
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        Timer {
            interval: 140; running: true; repeat: true
            property int step: 0
            function check(value,label) { if (!value) { Qt.quit(); throw new Error(label) } }
            function find(key) { navigate.destination = key; return navigate.findItem(contentColumn) }
            function click(key) {
                const button = find(key)
                check(button?.enabled && !button.contentItem.truncated, key)
                button.click()
            }
            onTriggered: {
                if (win.powerBusy) return
                switch (step++) {
                case 0:
                    check(find("power-performance").marked && win.firmware.eppTotal === 16,"initial probe")
                    click("power-maximum")
                    break
                case 1:
                    check(find("power-maximum").marked && win.needsTuning && !!find("powerResult"),"user mode after denial")
                    check(!WidgetPrefs.rotateWallpaper && !WidgetPrefs.memoryTracking,"soft limits")
                    click("retryPower")
                    break
                case 2:
                    check(!win.needsTuning && !win.powerError && find("powerEpp").text.includes("16 / 16"),"apply")
                    WidgetPrefs.save("language","en")
                    break
                case 3:
                    check(find("power-maximum").text === "Maximum saving","translated name")
                    click("power-balanced")
                    break
                case 4:
                    check(win.needsRestore && !!find("powerResult"),"retry after refused restore")
                    check(WidgetPrefs.rotateWallpaper && WidgetPrefs.memoryTracking,"user settings restored")
                    click("retryPower")
                    break
                case 5:
                    check(!win.needsRestore && !win.powerError && find("power-balanced").marked,"restore")
                    check(win.firmware.active === "performance" && !find("retryPower"),"original firmware")
                    console.log("Power control passed")
                    Qt.quit()
                }
            }
        }
        """, 1))
        self.assertIn("Power control passed", BENCH["run_scene"](env,entry))
        self.assertEqual((self.home/"requests").read_text().splitlines(), ["maximum","maximum","balanced","balanced"])
        prefs = json.loads((self.home/"kiroshi-control.json").read_text())
        self.assertEqual(prefs["powerMode"],"balanced")
        self.assertTrue(prefs["rotateWallpaper"] and prefs["memoryTracking"])

    def test_shell_lights_stop_and_resume_in_order(self):
        env, entry = BENCH["stage"](self.home, count=0, settings={
            "powerMode":"balanced", "keyboardLight":True, "lightStyle":"palette", "rotateWallpaper":True,
            "batteryHistory":True, "activityTracking":True, "backgroundTracking":True, "memoryTracking":True,
            "edgeWave":True, "asciiWallpaper":True, "updates":2, "music":1, "ioMap":4})
        BENCH["stub"](self.home/"bin/python3", '''
case "$2" in
    */keyboard-light.py)
        echo start >> "$HOME/log"
        while read -r line; do
            if [ "$line" = stop ]; then
                /usr/bin/sleep 0.46
                echo stopped >> "$HOME/log"
                exit 0
            fi
        done ;;
    */display-rate.py)
        echo "rate-$5" >> "$HOME/log"
        /usr/bin/sleep .42
        echo '{"status":"ok"}' ;;
esac''')
        entry.write_text("""import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    ToolWindows { id: hub }
    SessionHistory { id: journal; connected: true }
    FileView {
        id: events
        path: Quickshell.env("HOME")+"/log"
        preload: false
        blockAllReads: true
        printErrors: false
    }
    Timer {
        property int step: 0
        property double started: Date.now()
        interval: 60; repeat: true; running: true
        function check(value,label) { if (!value) { Qt.quit(); throw new Error(label) } }
        onTriggered: {
            events.reload()
            const calls = events.text().trim().split("\\n")
            check(Date.now()-started < 8500,"timed out at step "+step+" with "+calls.join())
            switch (step) {
            case 0:
                if (calls[0] !== "start") return
                check(WidgetPrefs.desktopWidgetsEnabled && WidgetFeeds.wantsUpdates && hub.trackingApps,"active feeds")
                check(Wallpaper.rotationTimer.running && WidgetPrefs.memoryTracking,"active timers")
                WidgetPrefs.save("powerMode","maximum")
                ++step
                break
            case 1:
                check(WidgetPrefs.maximumSaving && WidgetPrefs.savingPower && WidgetPrefs.ultraSaving,"inheritance")
                check(!WidgetPrefs.desktopWidgetsEnabled && !WidgetPrefs.activeWidgets.size,"widgets")
                check(!WidgetFeeds.metrics && !WidgetFeeds.wantsUpdates && !WidgetFeeds.musicEnabled,"feeds")
                check(!Wallpaper.rotationTimer.running && !WidgetPrefs.memoryTracking && !hub.trackingApps,"background")
                check(!WidgetPrefs.edgeWave && !WidgetPrefs.activeWallpaper && WidgetPrefs.panelEffect === "none","motion")
                check(WidgetPrefs.interval(8,false) === 60 && WidgetPrefs.interval(1,true) === 5,"cadence")
                check(journal.charting && !journal.idle.enabled && !journal.current,"history")
                journal.receive("battery null")
                journal.sample(Date.now(),65,5.2)
                journal.receive("battery "+JSON.stringify(journal.battery))
                check(journal.battery[0][3] === "maximum","maximum sample")
                ++step
                break
            case 2:
                // Exit while the display worker is still processing entry.
                if (!calls.includes("rate-maximum")) return
                WidgetPrefs.save("powerMode","balanced")
                ++step
                break
            case 3:
                if (calls.length < 5) return
                check(!WidgetPrefs.savingPower && WidgetPrefs.desktopWidgetsEnabled && hub.trackingApps,"resumed")
                check(Wallpaper.rotationTimer.running && WidgetPrefs.memoryTracking && WidgetFeeds.wantsUpdates,"timers resumed")
                check(WidgetPrefs.keyboardLight && WidgetPrefs.batteryHistory && journal.tracking,"settings intact")
                console.log("Power shell passed")
                Qt.quit()
            }
        }
    }
}""")
        self.assertIn("Power shell passed", BENCH["run_scene"](env,entry))
        self.assertEqual((self.home/"log").read_text().splitlines(),
                         ["start","stopped","rate-maximum","rate-","start"])


if __name__ == "__main__":
    unittest.main()
