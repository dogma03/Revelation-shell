"""All fixtures use isolated homes and stubbed session services."""
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "base/scripts"


def load(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "control" / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Sandbox(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.config = self.home / "config"
        self.config.mkdir()
        self.bin = self.home / "bin"
        self.bin.mkdir()
        self.env = dict(HOME=str(self.home), XDG_CONFIG_HOME=str(self.config),
                        XDG_RUNTIME_DIR=str(self.home), PATH=f"{self.bin}:/usr/bin",
                        LANG="C.UTF-8", DBUS_SESSION_BUS_ADDRESS=f"unix:path={self.home}/no-bus")

    def script(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/sh\n" + body)
        path.chmod(0o700)

    def python(self, path, *args, check=True):
        return subprocess.run([sys.executable, "-I", "-B", str(path), *map(str, args)], env=self.env,
                              text=True, capture_output=True, timeout=8, check=check)


class Terminal(Sandbox):
    def setUp(self):
        super().setUp()
        self.scripts = self.config / "quickshell/kiroshi/scripts"
        self.scripts.mkdir(parents=True)
        for name in ("terminal.zsh", "terminal-notify.py"):
            shutil.copy(SCRIPTS / name, self.scripts)
        self.rc = self.home / ".zshrc"
        self.rc.write_bytes(b"# customization\nexport EXAMPLE=test")
        self.rc.chmod(0o640)
        self.script("notify-send", 'printf "%s\\n" "$@" >> "$HOME/notice"\n')

    def hook(self, *args):
        return json.loads(self.python(self.scripts / "terminal-notify.py", *args).stdout)

    def test_idempotent_and_reversible(self):
        original = self.rc.read_bytes()
        self.assertFalse(self.hook("status")["active"])
        self.assertTrue(self.hook("enable", 30)["active"])
        self.assertEqual(self.hook("enable", 60)["seconds"], 60)
        self.assertEqual(self.rc.read_bytes().count(b"command notifications >>>"), 1)
        self.assertEqual(self.rc.stat().st_mode & 0o777, 0o640)
        self.assertFalse(self.hook("disable")["active"])
        self.assertEqual(self.rc.read_bytes(), original)
        self.assertFalse((self.config / "kiroshi-terminal-seconds").exists())

    def test_respect_content_added_after_enabling(self):
        self.hook("enable")
        with self.rc.open("ab") as stream:
            stream.write(b"export LATER=1\n")
        self.hook("disable")
        self.assertTrue(self.rc.read_bytes().endswith(b"EXAMPLE=test\nexport LATER=1\n"))

    def test_changed_block_and_symlink(self):
        self.hook("enable")
        self.rc.write_text(self.rc.read_text().replace("source ", "# custom "))
        old = self.rc.read_bytes()
        self.assertEqual(self.hook("disable")["error"], "changed")
        self.assertEqual(self.rc.read_bytes(), old)
        self.rc.rename(self.home / "dotfile")
        self.rc.symlink_to(self.home / "dotfile")
        self.assertEqual(self.hook("enable")["error"], "link")
        self.assertEqual(self.rc.read_bytes(), old)

    @unittest.skipUnless(shutil.which("zsh"), "zsh")
    def test_duration_result_and_no_command_text(self):
        self.hook("enable", 10)
        script = '''
source "$HOME/.zshrc"
_revelation_preexec "sensitive command"
(( _revelation_start -= 6 ))
_revelation_precmd
_revelation_preexec "sensitive command"
(( _revelation_start -= 31 ))
(exit 14)
_revelation_precmd
_revelation_precmd
'''
        result = subprocess.run(["zsh", "-fic", script], env=self.env, timeout=4, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        notice = self.home / "notice"
        for _ in range(100):
            if notice.exists() and notice.stat().st_size:
                break
            time.sleep(.01)
        text = notice.read_text()
        self.assertEqual(text.count("Revelation Shell"), 1)
        self.assertIn("31 с · Код выхода 14", text)
        self.assertNotIn("sensitive", text)
        (self.config / "kiroshi-control.json").write_text('{"language":"en"}')
        self.python(self.scripts / "terminal-notify.py", "emit", 10, 0)
        self.assertIn("10 s · Exit code 0", notice.read_text())


class DesktopArchive(Sandbox):
    def setUp(self):
        super().setUp()
        self.helper = ROOT / "control/desktop_archive.py"
        self.state = self.home / ".local/state/kiroshi"
        self.state.mkdir(parents=True)
        self.archive = self.home / "Мой рабочий стол.tar.gz"
        self.pref = self.config / "kiroshi-control.json"
        self.image = self.home / "Wallpapers/Space/A B.jpg"
        self.image.parent.mkdir(parents=True)
        self.image.write_bytes(b"image")
        (self.state / "wallpaper").write_text(str(self.image) + "\n")
        self.pref.write_text('{"monitorWidgets":{"DP-1":{"cpu":3}},"interfaceFont":"Test"}')
        self.font = self.home / "installed" / "selected.ttf"
        self.font.parent.mkdir()
        self.font.write_bytes(b"font")
        self.script("fc-match", 'printf "%s" "$HOME/installed/selected.ttf"\n')
        self.mango = self.config / "kiroshi-mango/config.conf"
        self.mango.parent.mkdir()
        self.mango.write_text(f"source={self.home}/.cache/wal/mango-colors.conf\n"
                              f"bind={self.config}/quickshell/kiroshi/script\n")
        (self.config / "mango").mkdir()
        (self.config / "mango/rules.conf").write_text("# rules")
        (self.config / "kiroshi-palettes.json").write_text("[]")
        (self.state / "notification-rules.json").write_text("{}")
        (self.state / "shell-stalls.json").write_text("[]")
        (self.state / "activity-today.json").write_text("[]")
        (self.home / ".zshrc").write_text("# private")
        (self.home / "Wallpapers/passwords.txt").write_text("private")
        (self.home / "Wallpapers/alias.jpg").symlink_to(self.home / ".zshrc")

    def invoke(self, *args):
        result = self.python(self.helper, *args, check=False)
        return json.loads(result.stdout)

    def malicious(self, records):
        with tarfile.open(self.archive, "w:gz") as tar:
            for name, kind, data in [
                    ("revelation-desktop.json", tarfile.REGTYPE, b'{"format":"revelation-desktop","version":1}'),
                    ("settings/kiroshi-control.json", tarfile.REGTYPE, b'{"changed":true}'), *records]:
                info = tarfile.TarInfo(name)
                info.type = kind
                if kind != tarfile.REGTYPE:
                    info.linkname = "/etc/passwd"
                info.size = len(data)
                tar.addfile(info, io.BytesIO(data))

    def test_export_restore_and_arch_installer(self):
        self.assertGreater(self.invoke("save", self.archive.as_uri())["files"], 5)
        self.assertEqual(self.archive.stat().st_mode & 0o777, 0o600)
        with tarfile.open(self.archive) as tar:
            names = tar.getnames()
            self.assertIn("fonts/Revelation/selected.ttf", names)
            self.assertIn("settings/kiroshi-palettes.json", names)
            self.assertIn("mango/rules.conf", names)
            self.assertFalse(any("passwords" in f or "stalls" in f or "activity" in f
                                 or "zshrc" in f or "alias" in f for f in names))
            self.assertTrue(all(info.isfile() for info in tar))
        saved = self.pref.read_bytes()
        self.pref.write_text('{"original":true}')
        self.image.unlink()
        report = self.invoke("inspect", self.archive)
        self.assertGreater(report["conflicts"], 2)
        result = self.invoke("restore", self.archive.as_uri(), report["id"])
        self.assertEqual(self.pref.read_bytes(), saved)
        before = Path(result["backup"]) / "settings/kiroshi-control.json"
        self.assertEqual(before.read_text(), '{"original":true}')
        self.assertEqual(self.image.read_bytes(), b"image")
        new = self.home / "fresh"
        (new / ".config").mkdir(parents=True)
        (new / ".config/kiroshi-palettes.json").write_text('["untouched"]')
        self.env.update(HOME=str(new), XDG_CONFIG_HOME=str(new / ".config"))
        self.python(ROOT / "arch/personal.py", "restore", self.archive)
        self.assertEqual((new / ".config/kiroshi-control.json").read_bytes(), saved)
        self.assertEqual((new / ".config/kiroshi-palettes.json").read_text(), '["untouched"]')
        self.assertEqual((new / ".config/kiroshi-mango/config.conf").read_text(),
                         f"source={new}/.cache/wal/mango-colors.conf\nbind={new}/.config/quickshell/kiroshi/script\n")
        self.assertEqual((new / ".local/state/kiroshi/wallpaper").read_text(),
                         f"{new}/Wallpapers/Space/A B.jpg\n")
        self.assertTrue((new / ".local/share/fonts/Revelation/selected.ttf").exists())

    def test_screen_capture_requires_local_opt_in_for_both_archive_formats(self):
        arch = ROOT / "arch/personal.py"
        self.pref.write_text('{"keyboardLight":true,"lightHi75":true,"lightAllKeyboards":true,"lightBrightness":55}')
        for legacy in (False, True):
            with self.subTest(legacy=legacy):
                member = "preferences.json" if legacy else "settings/kiroshi-control.json"
                if legacy:
                    self.python(arch, "pack", self.archive)
                else:
                    self.invoke("save", self.archive.as_uri())
                with tarfile.open(self.archive) as tar:
                    self.assertEqual(json.load(tar.extractfile(member)), {"lightBrightness":55})
                # A foreign archive can contain the switch even if our own exports omit it.
                with tarfile.open(self.archive, "w:gz") as tar:
                    if not legacy:
                        raw = b'{"format":"revelation-desktop","version":1}'
                        info = tarfile.TarInfo("revelation-desktop.json")
                        info.size = len(raw)
                        tar.addfile(info, io.BytesIO(raw))
                    tar.add(self.pref, member)
                original = self.pref.read_bytes()
                self.pref.unlink()
                self.python(arch, "restore", self.archive)
                self.assertEqual(json.loads(self.pref.read_text()), {"lightBrightness":55})
                self.pref.write_bytes(original)

    def test_changed_archive_requires_new_review(self):
        self.invoke("save", self.archive)
        report = self.invoke("inspect", self.archive)
        self.archive.write_bytes(b"replaced")
        self.assertEqual(self.invoke("restore", self.archive, report["id"])["error"], "changed")

    def test_block_untrusted_members_and_symlinks_before_writing(self):
        data = self.pref.read_bytes()
        module = load("desktop_archive")
        for name, kind, content in [
                ("Wallpapers/../escape.jpg", tarfile.REGTYPE, b"x"),
                ("/absolute.png", tarfile.REGTYPE, b"x"),
                ("mango/link.conf", tarfile.SYMTYPE, b""),
                ("Wallpapers/file.png", tarfile.LNKTYPE, b""),
                ("settings/kiroshi-control.json", tarfile.REGTYPE, b"{}"),
                ("state/wallpaper", tarfile.REGTYPE, b"Wallpapers/../../other.jpg"),
                ("state/wallpaper", tarfile.REGTYPE, b"Wallpapers/missing.png"),
                ("Wallpapers/alias.jpg", tarfile.REGTYPE, b"unsafe"),
                ("settings/session.sh", tarfile.REGTYPE, b"unsafe")]:
            self.malicious([(name, kind, content)])
            response = self.invoke("restore", self.archive, module.identify(self.archive))
            self.assertIn("error", response, name)
            self.assertEqual(self.pref.read_bytes(), data)
        self.assertEqual((self.home/".zshrc").read_text(), "# private")

    def test_external_wallpaper_and_fonts(self):
        outside = self.home / "current.png"
        outside.write_bytes(b"chosen")
        (self.state / "wallpaper").write_text(str(outside))
        fonts = self.home / ".local/share/fonts/Family"
        fonts.mkdir(parents=True)
        (fonts / "example.otf").write_bytes(b"custom")
        self.invoke("save", self.archive)
        with tarfile.open(self.archive) as archive:
            self.assertIn("fonts/Family/example.otf", archive.getnames())
            self.assertEqual(archive.extractfile("state/wallpaper").read(), b"Wallpapers/Revelation/current.png\n")
            self.assertEqual(archive.extractfile("Wallpapers/Revelation/current.png").read(), b"chosen")

    def test_old_settings_copy_validation(self):
        backup = load("backup")
        rule = dict(app="org.telegram.desktop", output="DP-2", tag=2)
        layout = {"DP-2": dict(cpu=3, widgetOrder=["cpu", "ram"])}
        backup.validate({"widgets": {"monitorWidgets": layout, "pauseCovered": True},
                         "appearance": {"windowRules": [rule], "pauseHeadphones": True, "safeSettings": True},
                         "power": {"batteryTarget": "23:59"}})
        for section in ({"widgets":{"monitorWidgets":{"DP-1":{"fake": 3}}}},
                        {"widgets":{"monitorWidgets":{"DP-2":{"cpu": 9}}}},
                        {"widgets":{"widgetOrder":["widgetOrder"]}},
                        {"appearance":{"windowRules":[dict(rule, tag=0)]}},
                        {"appearance":{"windowRules":[dict(rule, output="DP-1,tag")] }},
                        {"power":{"batteryTarget":"24:00"}}):
            with self.assertRaises(ValueError):
                backup.validate(section)


class SettingsGuard(Sandbox):
    def setUp(self):
        super().setUp()
        self.guard = load("guard")
        self.guard.CONFIG = self.config / "kiroshi-control.json"
        self.original = {"safeSettings": True, "barStyle": "classic", "unrelated": 123}
        self.guard.save(self.original)
        self.guard.health = lambda: ["ok", "0", "-"]
        self.guard.spawn_watch = lambda *args: None

    def test_first_snapshot_survives_rapid_edits(self):
        self.assertEqual(self.guard.apply({"barStyle": "compact"}), "applied")
        trial = self.guard.read()["_barTrial"]
        self.assertEqual(self.guard.apply({"barStyle": "spacious", "autoHideBar": True}), "applied")
        data = self.guard.read()
        second = data["_barTrial"]
        self.assertEqual(second["group"], trial["group"])
        self.assertNotEqual(second["token"], trial["token"])
        self.assertEqual(self.guard.finish("keep", trial["token"]), "stale")
        self.assertEqual(self.guard.finish("keep", second["token"]), "offline")
        data["unrelated"] = 321
        data["autoHideBar"] = False
        self.guard.save(data)
        self.assertEqual(self.guard.finish("revert", second["token"]), "restored")
        self.assertEqual(self.guard.read(), dict(self.original, unrelated=321, autoHideBar=False))

    def test_acknowledgement_must_match_running_revision(self):
        self.guard.health = lambda: ["missing"]
        self.assertEqual(self.guard.apply({"barEdge":"bottom"}), "offline")
        self.assertEqual(self.guard.read(), self.original)
        self.guard.health = lambda: ["ok", "0", "-"]
        self.guard.apply({"barEdge":"bottom"})
        trial = self.guard.read()["_barTrial"]
        self.guard.health = lambda: ["ok", "0", trial["token"]]
        self.assertEqual(self.guard.finish("keep", trial["token"]), "kept")
        self.guard.watch(trial["group"], 0, "-")
        self.assertEqual(self.guard.read(), dict(self.original,barEdge="bottom"))

    def test_watchdog_after_expiry(self):
        self.guard.apply({"interfaceFont":"Test"})
        data = self.guard.read()
        trial = data["_barTrial"]
        trial["until"] -= 20
        self.guard.save(data)
        self.guard.watch(trial["group"], 0, "-")
        self.assertEqual(self.guard.read(), self.original)

    def test_watcher_start_failure_leaves_original(self):
        with patch.object(self.guard,"spawn_watch",side_effect=OSError):
            with self.assertRaises(OSError):
                self.guard.apply({"barStyle":"spacious"})
        self.assertEqual(self.guard.read(), self.original)


class Resources(Sandbox):
    def setUp(self):
        super().setUp()
        self.usage = load("resources")
        self.proc = self.home / "proc"
        self.proc.mkdir()

    def put_process(self, pid, name, args, parent=1, cpu=10, start=10, pss=None):
        directory = self.proc / str(pid)
        directory.mkdir(exist_ok=True)
        fields = [0] * 22
        fields[1], fields[11], fields[12], fields[19], fields[21] = parent, cpu, 3, start, 100
        (directory / "stat").write_text(f"{pid} ({name}) " + " ".join(map(str,fields)))
        (directory / "cmdline").write_bytes(b"\0".join(os.fsencode(arg) for arg in args))
        if pss is not None:
            (directory/"smaps_rollup").write_text(f"Rss:  300 kB\nPss:  {pss} kB\n")

    def test_process_accounting(self):
        self.put_process(101, "qs", ["qs", "-c", "unrelated"])
        self.put_process(102, "qs", ["qs", "-n", "-d", "-c", "kiroshi"], pss=200)
        self.put_process(103, "mmsg", ["mmsg", "watch", "all-clients"], parent=102)
        self.put_process(104, "mmsg", ["mmsg", "watch", "all-clients"], parent=101)
        self.put_process(105, "qs", ["qs", "-c", "kiroshi", "ipc", "call", "secret"])
        self.put_process(106, "kiroshi-audio", ["kiroshi-audio"])
        self.put_process(107, "qs", ["qs", "--path", self.usage.CONTROL/"shell.qml"], pss=30)
        self.put_process(108, "python", ["python3","-I", self.usage.PROFILE/"scripts/screen-tools.py","edit"])
        self.put_process(109, "python", ["python3","/somewhere/script.py","secret"], parent=102)
        first, before = self.usage.snapshot(procfs=self.proc,now=1.0)
        self.assertTrue(all(row["cpu"] is None for row in first["rows"]))
        self.put_process(102,"qs", ["qs", "-n", "-d", "-c", "kiroshi"],
                         cpu=10+self.usage.TICKS, pss=250)
        self.put_process(106,"kiroshi-audio", ["kiroshi-audio"], start=20)
        second, _ = self.usage.snapshot(before, self.proc, 3.0)
        by_name = {row["name"]:row for row in second["rows"]}
        self.assertEqual(set(by_name),{"shell","audio","windows","control","capture"})
        self.assertEqual(by_name["windows"]["count"],1)
        self.assertEqual(by_name["shell"]["cpu"],50)
        self.assertEqual(by_name["shell"]["bytes"],250*1024)
        self.assertEqual(by_name["control"]["bytes"],30*1024)
        self.assertEqual(by_name["audio"]["bytes"],100*self.usage.PAGE)
        self.assertIsNone(by_name["audio"]["cpu"])
        self.assertNotIn("secret",json.dumps(second))

    def test_allocated_blocks_links_mounts_and_other(self):
        root = self.home / "Домашняя папка"
        sub = root / "big"
        sub.mkdir(parents=True)
        large = sub / "file"
        large.write_bytes(bytes(90*1024))
        os.link(large, sub/"again")
        (root/"link").symlink_to(root)
        (root/"nested-mount").mkdir()
        (root/"nested-mount/ignored").write_bytes(bytes(64000))
        with (root/"sparse").open("wb") as f:
            f.truncate(32*1024**2)
        for index in range(3):
            (root/str(index)).write_bytes(bytes(8192))
        with patch.object(self.usage,"mounts",return_value={root/"nested-mount"}):
            report = self.usage.disk_usage(root,limit=2)
        expected_bytes = sum(f.stat().st_blocks*512 for f in [sub, large, root/"sparse",
                                                                root/"0",root/"1",root/"2"])
        self.assertEqual(report["bytes"],expected_bytes)
        self.assertEqual(report["skipped"],1)
        self.assertEqual(report["entries"][0]["url"],sub.as_uri())
        self.assertEqual(report["entries"][-1]["name"],"")
        self.assertEqual(sum(row["bytes"] for row in report["entries"]),expected_bytes)
        self.assertEqual(self.usage.local_path(report["url"]), root)
        for loc in ("file://other/home", "file:///tmp/../bad", "https://invalid/"):
            with self.assertRaises(ValueError):
                self.usage.local_path(loc)


@unittest.skipUnless(shutil.which("qs") and shutil.which("qmltestrunner"), "Quickshell and Qt Test")
class WorkstationScene(Sandbox):
    def setUp(self):
        super().setUp()
        (self.bin/"python3").symlink_to(sys.executable)
        self.env.update(PATH=str(self.bin), QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
        shutil.copy(ROOT/"control/WidgetPrefs.qml",self.home)
        (self.home/"Theme.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
    property int barHeight: 30
    property string barPosition: "top"
    property string mono: "monospace"
    property color bg: "#080c10"
    property color fg: "#f7f7f7"
    property color muted: "#b2bdcd"
    property color surface: "#203040"
    property color accent: "#43a8ae"
    property color warn: "#ffa62b"
    property color line: "#304956"
}
""")

    def test_screen_tool_and_actual_editor_worker(self):
        from PIL import Image
        shutil.copy(ROOT/"tests/check-screenshot.qml",self.home/"shell.qml")
        for name in ("ScreenshotEditor.qml","ScannerCard.qml","ScrollStrip.qml","Lens.qml"):
            shutil.copy(ROOT/"quickshell"/name,self.home)
        (self.home/"scripts").mkdir()
        shutil.copy(SCRIPTS/"screen-tools.py",self.home/"scripts")
        source = (ROOT/"quickshell/ScreenTool.qml").read_text().replace("PanelWindow {","TestPanel {")
        # The offscreen backend has no Wayland layer role or keyboard grab.
        source = "\n".join(line for line in source.splitlines() if "WlrLayershell." not in line)
        (self.home/"ScreenTool.qml").write_text(source)
        (self.home/"TestPanel.qml").write_text("""import QtQuick
import Quickshell
FloatingWindow {
    property bool focusable
    property int exclusionMode
    component Sides: QtObject {
        property bool top
        property bool left
        property bool bottom
        property bool right
    }
    property Sides anchors: Sides {}
}
""")
        (self.config/"kiroshi-control.json").write_text("{}")
        Image.new("RGB", (960,480), "#35768b").save(self.home/"fixture.png")
        self.script("slurp",'echo "10,10 480x240"')
        self.script("grim",'/usr/bin/cat "$HOME/fixture.png"')
        self.script("wl-copy",'/usr/bin/cat > "$HOME/copy.png"')
        result = subprocess.run([shutil.which("qs"),"--path",self.home/"shell.qml"],env=self.env,
                                timeout=9,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
        self.assertIn("Screenshot editor passed",result.stdout)
        self.assertNotRegex(result.stdout,r"ERROR qml|Binding loop|ReferenceError|TypeError")
        saved, = (self.home/"Pictures/Revelation").glob("*.png")
        for path in (saved, self.home/"copy.png"):
            with Image.open(path) as frame:
                self.assertEqual(frame.size,(960,480))
                self.assertEqual(frame.getpixel((480,240)), (0,0,0))
                self.assertEqual(frame.getpixel((5,5)), (53,118,139))

    def test_editor_guard_and_window_events(self):
        for path in ("quickshell/ScreenshotEditor.qml","quickshell/WindowRouter.qml",
                     "quickshell/WindowOps.js","control/WidgetPrefs.qml","control/SettingsGuard.qml",
                     "control/guard.py"):
            shutil.copy(ROOT/path,self.home)
        shutil.copy(ROOT/"tests/check-workstation.qml",self.home/"shell.qml")
        (self.home/"image.ppm").write_bytes(b"P6\n400 200\n255\n"+bytes((55,100,160))*80000)
        prefs = self.config / "kiroshi-control.json"
        prefs.write_text(json.dumps(dict(safeSettings=True,pauseCovered=True,
                                         windowRules=[dict(app="chat",output="",tag=2)])))
        self.script("mmsg",'echo "$*" >> "$HOME/dispatch"\n')
        self.script("qs", """[ "$6" = barStatus ] || exit 2
exec python3 -I -c 'import os,json
prefs=json.load(open(os.environ["XDG_CONFIG_HOME"]+"/kiroshi-control.json"))
print("ok 0",prefs.get("_barTrial",{}).get("token","-"))'
""")
        result = subprocess.run([shutil.which("qs"),"--path",self.home/"shell.qml"],env=self.env,
                                timeout=10,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
        self.assertIn("Workstation checks passed",result.stdout)
        self.assertNotRegex(result.stdout, r"ERROR qml|WARN scene|Binding loop|ReferenceError|TypeError")
        self.assertEqual((self.home/"dispatch").read_text().splitlines(),["dispatch tagsilent,2 client,102"])
        self.assertNotIn("_barTrial",json.loads(prefs.read_text()))
