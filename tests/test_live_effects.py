"""Exercise actual glyph rendering, sharing lifecycle and the Control switches without a session."""
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))


@unittest.skipUnless(shutil.which("qs"), "Quickshell required")
class Effects(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)

    def test_screen_share_reaches_a_second_profile_without_saving_a_manual_flag(self):
        env, entry = BENCH["stage"](self.home,count=0,settings={"privacyIndicator":False})
        prefs = self.home/"kiroshi-control.json"
        original = prefs.read_bytes()
        events = [
            {"id":1,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{
                "media.class":"Video/Source","media.name":"xdpw-stream-ABC123"}}},
            {"id":2,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{
                "media.class":"Stream/Input/Video","media.name":"webrtc-consume-stream"}}},
            {"id":3,"type":"PipeWire:Interface:Link","info":{"state":"active","input-node-id":2,"output-node-id":1}}
        ]
        BENCH["stub"](self.home/"bin/pw-dump",
            "echo '[]'\n/usr/bin/sleep .42\necho '"+json.dumps(events,indent=2)+
            "'\n/usr/bin/sleep .52\necho '[{\"id\":3,\"info\":null}]'\nexec /usr/bin/sleep 4\n")
        entry.write_text("""import QtQuick
import Quickshell
ShellRoot {
    ToolWindows {}
    property bool seen: false
    Timer {
        interval: 40; repeat:true; running:true
        onTriggered: {
            if (WidgetPrefs.presenting) seen=true
            if (seen && !WidgetPrefs.presenting) { console.log("Shell restored"); Qt.quit() }
        }
    }
    Timer {interval:3000; running:true; onTriggered:Qt.quit()}
}""")
        reader = self.home/"reader"
        reader.mkdir()
        shutil.copy(ROOT/"control/WidgetPrefs.qml", reader)
        shutil.copy(entry,reader)
        other = reader/"shell.qml"
        other.write_text(other.read_text().replace("ToolWindows {}","")
                         .replace("Shell restored","Control restored"))
        with subprocess.Popen([shutil.which("qs"),"--path",other], env=env, text=True,
                              stdout=subprocess.PIPE,stderr=subprocess.STDOUT) as process:
            try:
                self.assertIn("Shell restored", BENCH["run_scene"](env,entry))
                log = process.communicate(timeout=6)[0]
                self.assertIn("Control restored",log)
            finally:
                if process.poll() is None:
                    process.kill()
        self.assertEqual((self.home/"revelation-share-default").read_text(),"idle")
        self.assertEqual(prefs.read_bytes(),original)

    def test_shell_privacy_closes_panels_without_replaying_private_notifications(self):
        env, entry = BENCH["stage"](self.home,count=0,settings={
            "privacyIndicator":False, "presenting":True, "inbox":1, "asciiWallpaper":True, "asciiClock":True})
        BENCH["stub"](self.home/"bin/pw-dump","echo '[]'\nexec /usr/bin/sleep 6")
        entry.write_text(entry.read_text().replace("ToolWindows {}", """ToolWindows { id: tools }
    Timer {
        interval: 150; running: true; repeat: true
        property int step: 0
        function check(ok, label) { if (!ok) { Qt.quit(); throw new Error(label) } }
        function notice(label) {
            Notif.handle({appName:"Telegram",summary:label,body:"private",urgency:1,actions:[],hints:{"suppress-sound":true},
                          closed:{connect:()=>{}},expire:function(){this.tracked=false}})
        }
        function event(...events) { CaptureFeed.accept(JSON.stringify(events)) }
        function link(id, target) {
            return {id,type:"Link",info:{"output-node-id":1,"input-node-id":target,state:"active"}}
        }
        onTriggered: {
            switch (step++) {
            case 0:
                check(!tools.privateMode && WidgetPrefs.asciiClock && WidgetPrefs.enabled("inbox"),"initial state")
                notice("before")
                Ui.notifyOpen = true
                event({id:1,type:"Node",info:{props:{"media.class":"Video/Source","media.name":"xdpw-stream-abcdef"}}},
                      {id:2,type:"Node",info:{props:{"media.class":"Stream/Input/Video","application.name":"Discord"}}},
                      {id:3,type:"Node",info:{props:{"media.class":"Stream/Input/Video","application.name":"Firefox"}}})
                break
            case 1:
                check(!tools.privateMode && Ui.notifyOpen && Notif.toasts.length === 1,"picker only")
                event(link(4,2),link(5,3))
                break
            case 2:
                check(tools.privateMode && !Ui.panelOpen && !Notif.toasts.length,"hide panel and popup")
                check(!WidgetPrefs.asciiClock && !WidgetPrefs.enabled("inbox"),"pause wallpaper and inbox")
                notice("during")
                event({id:4,info:null})
                break
            case 3:
                check(tools.privateMode && !Notif.toasts.length && Notif.history.length === 2,"second share")
                event({id:5,info:null})
                break
            default:
                check(!tools.privateMode && WidgetPrefs.asciiClock && WidgetPrefs.enabled("inbox"),"restore")
                check(!Ui.panelOpen && !Notif.toasts.length && Notif.history[0].summary === "during","no replay")
                notice("after")
                check(Notif.toasts.length === 1 && Notif.toasts[0].n.summary === "after","new popup")
                console.log("Privacy restored")
                Qt.quit()
            }
        }
    }"""))
        self.assertIn("Privacy restored",BENCH["run_scene"](env,entry))

    def test_clock_and_spectrum_use_the_current_glyphs(self):
        env, entry = BENCH["stage"](self.home,count=0)
        state = self.home / "state/kiroshi"
        state.mkdir(parents=True)
        picture = state / "filtered-0.png"
        render = runpy.run_path(str(ROOT/"base/scripts/wallpaper-ascii.py"))["render"]
        render(Image.new("RGB",(720,432),(30,102,160))).save(picture)
        original = picture.read_bytes()
        (state / "wallpaper-frame").write_text("ascii classic normal revision\n"+str(picture)+"\n")
        shutil.copyfile(ROOT/"tests/check-wall-effects.qml",entry)
        self.assertIn("Wallpaper renders passed",BENCH["run_scene"](env,entry))
        self.assertEqual(picture.read_bytes(),original)
        def load(name):
            with Image.open(self.home/(name+".png")) as source:
                return source.convert("RGB")
        base, low, high, silent, clock = map(load, ("base","low","high","silent","clock"))
        self.assertEqual(ImageChops.difference(base,silent).getbbox(), None)
        self.assertGreater(ImageChops.difference(base,high).getbbox()[0], 350)
        self.assertLess(ImageChops.difference(base,low).getbbox()[2], 370)
        brighter = darker = 0
        for a,b in zip(base.tobytes(),low.tobytes()):
            if a == 0:
                self.assertEqual(b, 0, "only existing ink may pulse")
            brighter += b > a
            darker += b < a
        self.assertGreater(min(brighter,darker),200)
        left,top,right,bottom = ImageChops.difference(base,clock).getbbox()
        self.assertTrue(200 < left < 275 and 445 < right < 526, (left,right))
        self.assertTrue(125 < top < 200 and 235 < bottom < 315,(top,bottom))

    def test_music_gates_and_shared_analyzer(self):
        env, entry = BENCH["stage"](self.home,count=0,settings={"asciiWallpaper":True,"music":0,"presenting":True})
        feed = entry.parent/"WidgetFeeds.qml"
        feed.write_text(feed.read_text().replace("Sys.media.playing","true"))
        BENCH["stub"](self.home/"bin/cava", r'''
echo start >> "$HOME/cava.log"
echo '1;1;1;1;1;1;1;1;1;1;2;2;2;2;2;2;2;2;2;2;'
exec /usr/bin/sleep 6
''')
        entry.write_text("""import QtQuick
import Quickshell
ShellRoot {
    readonly property var audio: WidgetFeeds
    Timer {
        interval: 160; repeat: true; running: true
        property int step: 0
        function check(value,label) { if (!value) { Qt.quit(); throw new Error(label) } }
        onTriggered: {
            switch (step++) {
            case 0:
                check(!WidgetPrefs.asciiClock && !WidgetPrefs.asciiMusic && !WidgetPrefs.presenting,"opt-ins and legacy settings")
                WidgetPrefs.save("asciiClock",true)
                check(WidgetPrefs.asciiClock && !WidgetFeeds.needsAudio,"silent clock")
                WidgetPrefs.save("asciiMusic",true)
                break
            case 1:
                check(WidgetFeeds.needsAudio && WidgetFeeds.levels.length === 20,"playback")
                WidgetPrefs.save("edgeWave",true)
                WidgetPrefs.save("edgeWave",false)
                check(WidgetFeeds.analyzer.running,"share analyzer")
                WidgetPrefs.coveredWallpapers = Quickshell.screens.map(s => s.name)
                check(!WidgetFeeds.needsAudio && WidgetPrefs.enabled("cpu"),"covered without pausing other widgets")
                break
            case 2:
                check(!WidgetFeeds.analyzer.running,"stop when hidden")
                WidgetPrefs.coveredWallpapers = []
                for (const flags of [{minimalBar:true},{powerMode:"eco"},{asciiWallpaper:false},{asciiEnabled:false}]) {
                    WidgetPrefs.saveValues(flags)
                    check(!WidgetPrefs.asciiClock && !WidgetPrefs.asciiMusic && !WidgetFeeds.needsAudio,"stop effects")
                    WidgetPrefs.saveValues({minimalBar:false,powerMode:"balanced",asciiWallpaper:true,asciiEnabled:true})
                }
                WidgetPrefs.sessionLocked = true
                check(!WidgetPrefs.asciiClock && !WidgetFeeds.needsAudio,"stop when locked")
                WidgetPrefs.sessionLocked = false
                WidgetPrefs.publishShare("sharing")
                check(!WidgetPrefs.asciiClock && !WidgetFeeds.needsAudio,"stop when presenting")
                WidgetPrefs.publishShare("idle")
                check(WidgetPrefs.asciiClock && WidgetFeeds.needsAudio,"resume")
                Qt.quit()
                console.log("Music gates passed")
                break
            }
        }
    }
}
""")
        self.assertIn("Music gates passed",BENCH["run_scene"](env,entry))
        self.assertTrue((self.home/"cava.log").exists())

    def test_control_panel_and_native_touchpad_roundtrip(self):
        env, entry = BENCH["stage"](self.home,control=True,count=0, settings={
            "language":"en", "keyboardLight":True, "presenting":True, "asciiWallpaper":True})
        env["KIROSHI_SECTION"] = "touchpad"
        config = self.home / "mango/config.conf"
        config.parent.mkdir()
        config.write_text("disable_trackpad=0\n")
        shutil.copy(ROOT/"control/session.py",entry.parent)
        BENCH["stub"](self.home/"bin/python3",r'''
case "$2" in */session.py) exec /usr/bin/python3 "$@" ;; esac''')
        BENCH["stub"](self.home/"bin/mmsg",'echo "$*" >> "$HOME/commands"; echo \'{"success":true}\'')
        BENCH["stub"](self.home/"bin/qs",r'''
if [ "$6" = keyboardLight ]; then
  echo "$7" >> "$HOME/signals"
  echo '{"state":"sync","device":"ASUS TUF","output":"palette","color":"#8853ff"}'
fi''')
        shutil.copy(ROOT/"tests/check-live-controls.qml",entry.parent/"LiveCheck.qml")
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        LiveCheck { host: win; navigation: navigate; column: contentColumn }
""",1))
        self.assertIn("Live controls passed",BENCH["run_scene"](env,entry))
        self.assertEqual(config.read_text(),"disable_trackpad=0\n")
        self.assertEqual([s for s in (self.home/"commands").read_text().splitlines() if not s.startswith("get ")],[
            "dispatch setoption,trackpad_send_events_mode,2","dispatch setoption,trackpad_send_events_mode,0"])
        prefs = json.loads((self.home/"kiroshi-control.json").read_text())
        self.assertTrue(all(prefs[k] for k in ("lightLayout","lightNotifications","asciiMusic","asciiClock")))
        self.assertEqual(prefs["lightStyle"],"palette")
        self.assertEqual(prefs["lightSlot"],3)
        self.assertEqual(prefs["lightCalibration"]["blue"],75)
        self.assertIn("test-notice",(self.home/"signals").read_text().splitlines())
