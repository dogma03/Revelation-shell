"""Session features with a fake display, clipboard and compositor."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


def load(path):
    spec = importlib.util.spec_from_file_location(Path(path).stem, ROOT/path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


layout = load("base/scripts/layout-fix.py")
rates = load("base/scripts/display-rate.py")
workspace = load("base/scripts/workspace.py")
keys = load("control/brightness-keys.py")
backup = load("control/backup.py")


class Layout(unittest.TestCase):
    def test_letters_and_keys(self):
        for raw, expected in [
            ("ghbdtn", "привет"), ("Ghbdtn, vbh!", "Приветб мир!"),
            ("Ghbdtn? vbh!", "Привет, мир!"), ("руддщ", "hello"),
            ("1234", "1234"), ("ghbdtn, руддщ", "привет, hello"),
            ("\x60[j;", "ёхож"), ("Ёж", "~;"),
        ]:
            self.assertEqual(layout.convert(raw), expected, raw)

    def test_output_is_stdin_only_and_focus_is_rechecked(self):
        for app, data, second, tool, status in [
            ("Editor", b"ghbdtn", 3, True, "ok"),
            ("Editor", b"ghbdtn", 3, False, "copied"),
            ("org.wezfurlong.wezterm", b"ghbdtn", 3, True, "copied"),
            ("kitty", b"ghbdtn", 3, True, "copied"),
            ("Editor", b"ghbdtn\n", 3, True, "copied"),
            ("Editor", b"ghbdtn", 4, True, "focus"),
            ("Editor", b"", 3, True, "empty"),
            ("Editor", b"123", 3, True, "unchanged"),
        ]:
            with self.subTest(app=app, data=data, status=status), \
                    patch.object(layout,"focus",side_effect=[(3,app),(second,app)]), \
                    patch.object(layout.shutil,"which",return_value=tool), \
                    patch.object(layout.time,"sleep"), \
                    patch.object(layout,"run",return_value=data) as run:
                self.assertEqual(layout.correct(), status)
                if status in ("ok","copied"):
                    cmd, content = run.call_args.args
                    self.assertEqual(cmd[0],"wtype" if status=="ok" else "wl-copy")
                    self.assertEqual(content,layout.convert(data.decode()).encode())
                    self.assertNotIn("привет", " ".join(cmd))
                else:
                    self.assertEqual(run.call_count,1)

    def test_shortcut_preserves_user_bindings(self):
        for tail in ("","\n","\r\n"):
            source = "bind=SUPER,Q,killclient"+tail
            added,_ = keys.correction_edit(source,"add")
            self.assertIn("bindr=SUPER+SHIFT,X,",added)
            self.assertEqual(keys.correction_edit(added,"add")[0],added)
            self.assertEqual(keys.correction_edit(added,"remove")[0],source)
        custom = "bind=SHIFT + SUPER, x, spawn, my-tool"
        self.assertEqual(keys.correction_edit(custom,"add"), (custom,"bound"))


class Display(unittest.TestCase):
    def setUp(self):
        self.output = dict(name="eDP-1",enabled=True,modes=[
            dict(width=1920,height=1200,refresh=59.997002),
            dict(width=1920,height=1200,refresh=144000,current=True),
            dict(width=1280,height=720,refresh=120),
        ])
        self.plan = dict(name="eDP-1",width=1920,height=1200,battery=59997,ac=144000)

    def test_only_matching_advertised_modes(self):
        result = rates.panels([self.output,dict(self.output,name="DP-1"),
                              dict(self.output,enabled=False),dict(self.output,name="HDMI-A-1")])
        self.assertEqual(len(result),1)
        self.assertEqual(result[0]["rates"],[59997,144000])
        self.assertEqual(result[0]["current"],144000)
        with tempfile.TemporaryDirectory() as home, patch.object(rates,"outputs",return_value=result), \
                patch.object(rates,"run") as run:
            state = Path(home)/"owner"
            self.assertEqual(rates.apply(dict(self.plan,battery=120000),"battery",state),"unsupported")
            self.assertEqual(rates.apply(self.plan,"ac",state),"ok")
            self.assertFalse(run.called)
            self.assertEqual(rates.apply(self.plan,"battery",state),"ok")
            self.assertEqual(run.call_args_list[0].args,("--dryrun","--output","eDP-1","--mode","1920x1200@59.997Hz"))
            self.assertEqual(run.call_args.args,run.call_args_list[0].args[1:])
            self.assertEqual(state.stat().st_mode & 0o777,0o600)
            result[0]["current"] = 59997
            self.assertEqual(rates.apply(None,"",state),"ok")
            self.assertEqual(run.call_args.args[-1],"1920x1200@144.000Hz")
            self.assertFalse(state.exists())

    def test_manual_override_and_refused_mode(self):
        outputs = rates.panels([self.output])
        with tempfile.TemporaryDirectory() as home, patch.object(rates,"outputs",return_value=outputs), \
                patch.object(rates,"run") as run:
            state = Path(home)/"owner"
            run.side_effect = subprocess.CalledProcessError(1,"wlr-randr")
            with self.assertRaises(subprocess.CalledProcessError):
                rates.apply(self.plan,"battery",state)
            run.assert_called_once()
            self.assertFalse(state.exists())
            run.side_effect = None
            rates.apply(self.plan,"battery",state)
            run.reset_mock()
            rates.apply(None,"",state)
            run.assert_not_called()


class Workspace(unittest.TestCase):
    def setUp(self):
        self.monitor = dict(name="eDP-1",x=1200,y=20,width=1920,height=1200)
        self.client = dict(id=91,appid="org.example.Editor",monitor="eDP-1",tags=[6,4],
                           x=1420,y=240,width=780,height=620,is_floating=True,
                           title="private title",pid=451,command="ignored")

    def test_private_snapshot_and_once_per_session(self):
        rows = workspace.snapshot([self.client,dict(self.client,appid="qs"),dict(self.client,is_scratchpad=True)],
                                  [self.monitor])
        self.assertEqual(rows,[dict(app="org.example.Editor",output="eDP-1",tags=[4,6],
                                    box=[220,220,780,620],floating=True)])
        with tempfile.TemporaryDirectory() as home:
            marker = Path(home)/"marker"
            state = Path(home)/"workspace.json"
            instance = Path(home)/"socket"
            instance.touch()
            with patch.object(workspace,"STATE",state),patch.object(workspace,"MARKER",marker), \
                    patch.dict(os.environ,MANGO_INSTANCE_SIGNATURE=str(instance)), \
                    patch.object(workspace,"objects",side_effect=[[self.client],[self.monitor]]), \
                    patch.object(workspace,"restore",return_value={"status":"restored"}) as restore:
                self.assertEqual(workspace.main("save")["count"],1)
                self.assertEqual(state.stat().st_mode & 0o777,0o600)
                self.assertEqual(workspace.main("auto")["status"],"skipped")
                marker.unlink()
                self.assertEqual(workspace.main("auto")["status"],"restored")
                self.assertEqual(workspace.main("auto")["status"],"skipped")
                restore.assert_called_once_with(rows)
                workspace.atomic(state,[dict(rows[0],output="eDP-1,injected")])
                self.assertEqual(workspace.saved(),[])
                workspace.main("clear")
                self.assertFalse(state.exists())

    def test_relative_geometry_and_window_id(self):
        rows=workspace.snapshot([self.client],[self.monitor])
        copy=dict(self.client, x=10,y=100,width=500,height=480,tags=[1],monitor="DP-1",is_floating=False)
        commands=[]
        def fake(*args):
            if args[:2]==("get","client"):
                self.assertEqual(args[2],"91")
                return {"client":copy.copy()}
            self.assertEqual(args[0],"dispatch")
            self.assertEqual(args[2],"client,91")
            commands.append(args[1])
            action,*values = args[1].split(",")
            if action=="tagcrossmon": copy.update(monitor=values[1],tags=[int(values[0])])
            if action=="toggletag": copy["tags"].append(int(values[0]))
            if action=="togglefloating": copy.update(is_floating=True)
            if action in ("movewin","resizewin"):
                for key,delta in zip(("x","y") if action=="movewin" else ("width","height"),values):
                    copy[key] += int(delta)
            return {"success":True}
        with patch.object(workspace,"mango",fake):
            self.assertTrue(workspace.arrange(rows[0],copy,{"eDP-1":self.monitor}))
        self.assertEqual(commands,["tagcrossmon,4,eDP-1","toggletag,6","togglefloating",
                                   "resizewin,+280,+140","movewin,+1410,+140"])
        self.assertEqual(workspace.geometry(copy),workspace.geometry(self.client))

    def test_missing_windows_and_ignored_dispatch(self):
        rows = workspace.snapshot([dict(self.client,tags=[1]),self.client],[self.monitor])
        with patch.object(workspace,"objects",side_effect=[[self.monitor],[self.client]]), \
                patch.object(workspace,"arrange",return_value=True) as arrange:
            self.assertEqual(workspace.restore(rows)["placed"],1)
            self.assertEqual(arrange.call_args.args[0]["tags"],[4,6])
        with patch.object(workspace,"mango",side_effect=[self.client,{"success":True},self.client]):
            self.assertFalse(workspace.arrange(rows[0],self.client,{"eDP-1":self.monitor}))

    def test_only_existing_desktop_entries_launch_once(self):
        with tempfile.TemporaryDirectory() as home, patch.dict(os.environ,XDG_DATA_HOME=home,XDG_DATA_DIRS=home):
            apps = Path(home)/"applications"
            apps.mkdir()
            f = apps/"editor.desktop"
            f.write_text("[Desktop Entry]\nType=Application\nName=Editor\nExec=editor\nStartupWMClass=org.example.Editor\n")
            (apps/"hidden.desktop").write_text("[Desktop Entry]\nType=Application\nHidden=true\nExec=no\n")
            rows=workspace.snapshot([self.client,self.client,dict(self.client,appid="hidden")],[self.monitor])
            with patch.object(workspace,"objects",side_effect=[[self.monitor],[],[self.client],[self.client]]), \
                    patch.object(workspace.time,"sleep"),patch.object(workspace,"start",return_value=True) as launch, \
                    patch.object(workspace,"arrange",return_value=True):
                result = workspace.restore(rows)
                launch.assert_called_once_with(f)
                self.assertEqual(result,dict(status="restored",placed=1,started=1,count=3))


class Settings(unittest.TestCase):
    def test_portable_settings(self):
        backup.validate(dict(widgets=dict(processes=1),appearance=dict(rememberLayout=True,processSort="mem",privacyIndicator=True),
                             power=dict(healthHistory=True),ascii=dict(asciiRepel=True,asciiTransition=True)))
        for key,value in [("restoreWorkspace",True),("privacyIndicator",1),("refreshPlan",{}),
                          ("stallLogging",True),("processSort","invalid")]:
            with self.assertRaises(ValueError):
                backup.validate({"appearance":{key:value}})


@unittest.skipUnless(shutil.which("qs"),"requires Quickshell")
class Session(unittest.TestCase):
    @unittest.skipUnless(shutil.which("qmltestrunner"),"requires Qt Test")
    def test_wallpaper_colours_and_pointer(self):
        from PIL import Image
        renderer = load("base/scripts/wallpaper-ascii.py")
        with tempfile.TemporaryDirectory() as directory:
            tmp = Path(directory)
            for path in ["control/WidgetPrefs.qml","quickshell/WallpaperFrame.qml","quickshell/WallpaperField.qml",
                         "quickshell/WallpaperRhythm.qml","quickshell/WallpaperClock.qml",
                         "lock/WallpaperTransition.qml","lock/Transition.js","lock/Cells.js"]:
                shutil.copy(ROOT/path,tmp)
            shutil.copy(ROOT/"tests/check-wallpaper-frame.qml",tmp/"shell.qml")
            (tmp/"kiroshi-control.json").write_text("{}")
            state = tmp/"kiroshi"
            state.mkdir()
            png = state/"filtered-0.png"
            renderer.render(Image.new("RGB",(360,216),(26,198,224))).save(png)
            (state/"wallpaper-frame").write_text("ascii classic normal test\n"+str(png)+"\n")
            env = dict(HOME=directory,LANG="C.UTF-8",PATH=directory,XDG_RUNTIME_DIR=directory,
                       XDG_CONFIG_HOME=directory,XDG_CACHE_HOME=directory,XDG_STATE_HOME=directory,
                       DBUS_SESSION_BUS_ADDRESS="unix:path="+directory+"/no-bus",
                       QT_QPA_PLATFORM="offscreen",QT_QUICK_BACKEND="software")
            result = subprocess.run([shutil.which("qs"),"-p",str(tmp/"shell.qml")],env=env,
                                    capture_output=True,text=True,timeout=6)
            log = result.stdout+result.stderr
            self.assertEqual(result.returncode,0,log)
            self.assertNotRegex(log,r"Capture timed out|WARN scene|Binding loop|ReferenceError|TypeError|Error: ")
            for name in ("particles","patch"):
                with Image.open(tmp/(name+".png")) as picture:
                    frame = picture.convert("RGBA")
                    # The real image uses cyan and black, target letters are pink.
                    self.assertGreater(sum(n for n,(r,g,b,a) in frame.getcolors(100000)
                                           if a>120 and g>80 and b>80 and r<70),100,name)
                    if name=="patch":
                        self.assertEqual(frame.getpixel((0,0))[3],0)
                        self.assertEqual(frame.getpixel((180,108)),(0,0,0,255))

    def test_timers_capture_and_layout(self):
        with tempfile.TemporaryDirectory() as directory:
            tmp = Path(directory)
            for name in ["QuickTimers.qml","TimerUtils.js","CaptureFeed.qml","CaptureModel.js","TypingTools.qml"]:
                shutil.copy(ROOT/"quickshell"/name,tmp/name)
            shutil.copy(ROOT/"control/WidgetPrefs.qml",tmp)
            shutil.copy(ROOT/"tests/check-revelation.qml",tmp/"shell.qml")
            (tmp/"KbLayout.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
    property bool mango: true
    property string activeCode: "US"
    property int switches: 0
    function next() { ++switches; activeCode = activeCode === "US" ? "RU" : "US" }
}""")
            (tmp/"Sys.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
    readonly property QtObject telemetry: QtObject {
        property var directCameras: []
        property QtObject history: QtObject { property bool locked: false }
    }
}""")
            (tmp/"kiroshi-control.json").write_text('{"rememberLayout":true,"privacyIndicator":true}')
            (tmp/"revelation-timers.json").write_text(json.dumps([dict(due=int(time.time()*1000)+780000,label="restore")]))
            graph=[
                {"id":1,"type":"PipeWire:Interface:Node","info":{"props":{"media.class":"Audio/Source"}}},
                {"id":2,"type":"PipeWire:Interface:Node","info":{"props":{"media.class":"Stream/Input/Audio","application.name":"Recorder"}}},
                {"id":4,"type":"PipeWire:Interface:Link","info":{"input-node-id":2,"output-node-id":1,"state":"active"}},
            ]
            monitor=tmp/"pw-dump"
            monitor.write_text("#!/bin/sh\nprintf '%s\\n' '"+json.dumps(graph,indent=2)+"'\nexec /usr/bin/sleep 6\n")
            monitor.chmod(0o700)
            notify=tmp/"notify-send"
            notify.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "$HOME/sent"\n')
            notify.chmod(0o700)
            env = dict(HOME=directory,LANG="C.UTF-8",PATH=directory,XDG_RUNTIME_DIR=directory,
                       XDG_CONFIG_HOME=directory,XDG_CACHE_HOME=directory,XDG_DATA_HOME=directory,
                       DBUS_SESSION_BUS_ADDRESS="unix:path="+directory+"/no-bus",
                       QT_QPA_PLATFORM="offscreen",QT_QUICK_BACKEND="software")
            result = subprocess.run([shutil.which("qs"),"-p",str(tmp/"shell.qml")],env=env,
                                    capture_output=True,text=True,timeout=8)
            log = result.stdout+result.stderr
            self.assertIn("Revelation session checks passed",log)
            self.assertNotRegex(log,r"ERROR qml|WARN scene|Binding loop|ReferenceError|TypeError|Error: ")
            self.assertNotIn("secret",(tmp/"sent").read_text())
            self.assertIn("Время вышло",(tmp/"sent").read_text())
            self.assertEqual((tmp/"revelation-timers.json").read_text(),"[]")
