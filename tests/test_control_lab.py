"""Read-only fixtures for hardware, panel layouts, package review and photo scenes."""
import importlib.util
import json
import os
from pathlib import Path
import runpy
import shutil
import struct
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))


def helper(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "control" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class TemporaryHome(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)


@unittest.skipUnless(shutil.which("qs"), "Quickshell required")
class Scenes(TemporaryHome):
    def test_panels_power_and_mouse(self):
        env, entry = BENCH["stage"](self.home, settings={"panelAnimations": False}, count=0)
        BENCH["stub"](self.home / "bin/kiroshi-control", 'echo "$@" >> "$HOME/navigation"')
        BENCH["stub"](self.home / "bin/python3", """
case "$2" in
    */vxe.py)
        echo called >> "$HOME/mouse.log"
        echo '{"status":"ok","wired":false,"level":67}' ;;
esac""")
        BENCH["stub"](entry.parent / "kiroshi-telemetry", """
echo "telemetry 1 20 55 1 100 -1 -1 -1 0 32 35.2 Charging 89 190 64 72 Wh 1 80 64"
while read -r line; do
    echo "$line" >> "$HOME/jobs"
    case "$line" in
        growth) echo 'growth {"count":8,"rows":[]}' ;;
    esac
done""")
        # Test actual sections, including those nested inside popup windows.
        for filename, body in [("AudioPanel.qml", "body"), ("MediaPanel.qml", "content")]:
            panel = entry.parent / filename
            panel.write_text(panel.read_text().replace("id: panel\n", f"id: panel\n    property alias testBody: {body}\n", 1)
                             .replace("PanelEntrance {", "PanelEntrance {\n            visible: true", 1))
        net = entry.parent / "Net.qml"
        net.write_text(net.read_text().replace("bool available: wifi !== null", "bool available: true")
                       .replace("bool enabled: Networking.wifiEnabled", "bool enabled: true")
                       .replace("wifi ? wifi.networks.values : []",
                                '[{name:"Lab",connected:false,known:true,signalStrength:0.8}]'))
        (self.home / "tile.ppm").write_bytes(b"P6\n4 4\n255\n" + b"\x22\x51\x63" * 16)
        shutil.copyfile(ROOT / "tests/check-panel-stack.qml", entry)
        log = BENCH["run_scene"](env, entry)
        self.assertIn("Panel stacks OK", log)
        self.assertEqual((self.home / "navigation").read_text().strip(), "--section performance")
        self.assertNotRegex(log, "already taken|cell already occupied|Layout polish|recursive rearrange")
        self.assertEqual((self.home / "mouse.log").read_text().splitlines(), ["called"])
        jobs = (self.home / "jobs").read_text().splitlines()
        self.assertEqual(jobs.count("growth"), 1)
        self.assertIn("growth off", jobs)

    def test_control_presentation(self):
        env, entry = BENCH["stage"](self.home, control=True, count=0)
        env["KIROSHI_SECTION"] = "panels"
        BENCH["stub"](self.home / "bin/python3", r'''
case "$2" in
    */vxe.py) echo '{"status":"ok","wired":false,"level":63}' ;;
    */maintenance.py)
        read -r request
        echo "$request" >> "$HOME/checks"
        case "$request" in
            *orphans*) echo '{"rows":[{"name":"sample","size":2048,"version":"1.0"}]}' ;;
            *disks*) echo '{"rows":[{"id":"nvme0n1","size":500000000000,"model":"Example"}],"installed":true}' ;;
            *smart*) echo '{"report":{"passed":true,"hours":900,"written":1010000000000,"used":8}}' ;;
        esac ;;
esac''')
        BENCH["stub"](self.home / "bin/qs", r'''
case "$*" in
    *memoryGrowth*) echo '{"enabled":true,"stats":{"count":5,"samples":25,"flagged":1,"rows":[{"name":"test","pid":1400,"delta":220,"flag":true,"points":[100,114,190,320]}]}}' ;;
esac''')
        shutil.copyfile(ROOT / "tests/check-control-lab.qml", entry.parent / "LabCheck.qml")
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        LabCheck { host: win; column: contentColumn; navigation: navigate }
""", 1))
        log = BENCH["run_scene"](env, entry)
        self.assertIn("Control lab OK", log)
        self.assertEqual([json.loads(row)["action"] for row in (self.home / "checks").read_text().splitlines()],
                         ["orphans", "disks", "smart"])


class Mouse(TemporaryHome):
    def setUp(self):
        super().setUp()
        self.vxe = helper("vxe")

    def device(self, index, product, interface="01", suffix=bytes.fromhex("7508951081009100c0")):
        node = self.home / f"hidraw{index}"
        hid = node / "device"
        hid.mkdir(parents=True)
        (hid / "uevent").write_text(f"HID_ID=0003:00003554:0000{product}\n")
        (node / "bInterfaceNumber").write_text(interface)
        (hid / "report_descriptor").write_bytes(self.vxe.CONTROL + suffix)

    def test_only_matching_vendor_interface_and_descriptor(self):
        self.device(0, "F58E", interface="00")
        self.device(1, "F58E")
        self.device(2, "F58D")
        self.device(3, "F58F", suffix=b"")
        self.device(4, "F58F")
        self.device(5, "F58E", suffix=bytes.fromhex("750895108100c0"))
        self.assertEqual(self.vxe.receivers(self.home), [("hidraw4", 0xf58f), ("hidraw1", 0xf58e)])

    @staticmethod
    def packet(cmd=4, value=63, report=8):
        data = bytes([report, cmd, 0, 0, 0, 2, value, 0, 15, 84]) + bytes(6)
        return data + bytes([(0x55-sum(data)) % 256])

    def test_battery_and_link_reports(self):
        self.assertEqual(set(self.vxe.QUERY), {3, 4})
        for cmd, check in [(3, 0x4a), (4, 0x49)]:
            self.assertEqual(self.vxe.QUERY[cmd], bytes([8, cmd])+bytes(14)+bytes([check]))
        for level in (0, 1, 37, 100):
            self.assertEqual(self.vxe.response(self.packet(value=level), 4), level)
        self.assertEqual(self.vxe.response(self.packet(3, 0), 3), 0)
        self.assertEqual(self.vxe.response(self.packet(report=9) + bytes(47), 4), 63)
        for invalid in (self.packet(3, 1), self.packet(value=110), self.packet(report=7), self.vxe.QUERY[4],
                        self.packet()[:-1], self.packet()[:-1]+b"\0", b""):
            self.assertIsNone(self.vxe.response(invalid, 4))

    def test_receiver_only_writes_two_fixed_status_queries(self):
        v = self.vxe
        info = struct.pack("=IHH", 3, 0x3554, 0xf58e)
        with (patch.object(v.os, "open", return_value=42), patch.object(v.os, "close") as close,
              patch.object(v.fcntl, "ioctl", return_value=info), patch.object(v.fcntl, "flock"),
              patch.object(v.select, "select", return_value=([42], [], [])),
              patch.object(v.os, "write", return_value=17) as write,
              patch.object(v.os, "read", side_effect=[b"\x01", self.packet(3, 1), self.packet(), self.packet(3, 0)])):
            self.assertEqual(v.probe("hidraw5", 0xf58e), {"status": "ok", "level": 63})
            self.assertEqual(v.probe("hidraw5", 0xf58e)["status"], "asleep")
            self.assertEqual(v.probe("hidraw5", 0xf58f)["status"], "missing")
            self.assertEqual([c.args[1] for c in write.call_args_list], [v.QUERY[i] for i in (3, 4, 3)])
            self.assertEqual(close.call_count, 3)

    def test_hotplug_permissions_and_timeout(self):
        v = self.vxe
        with patch.object(v, "receivers", return_value=[]):
            self.assertEqual(v.sample(), {"status":"missing"})
        with patch.object(v, "receivers", return_value=[("hidraw3", 0xf58e)]):
            for error, state in [(PermissionError, "permission"), (FileNotFoundError, "unavailable"),
                                 (BlockingIOError, "busy"), (OSError, "error")]:
                with patch.object(v, "probe", side_effect=error):
                    self.assertEqual(v.sample(), {"status":state})
        with patch.object(v.os, "write", return_value=17), patch.object(v.select, "select", return_value=([],[],[])):
            self.assertIsNone(v.request(42, 4))


class Maintenance(TemporaryHome):
    def setUp(self):
        super().setUp()
        self.job = helper("maintenance")

    def test_package_list_uses_print_only(self):
        job = self.job
        queries = [subprocess.CompletedProcess([], 0, "one\ntwo\n", ""),
                   subprocess.CompletedProcess([], 0, "one|1.2|110\ntwo|3.0|520\n", "")]
        with patch.object(job, "query", side_effect=queries) as run:
            data = job.inventory()
        self.assertEqual(data[0], {"name":"two", "version":"3.0", "size":520})
        self.assertEqual([call.args for call in run.call_args_list],
                         [("-Qdtq",), ("-Rp", "--print-format", "%n|%v|%s", "--", "one", "two")])
        with patch.object(job, "query", return_value=subprocess.CompletedProcess([], 1, "", "")):
            self.assertEqual(job.inventory(), [])

    def test_confirmation_rechecks_only_the_selected_package(self):
        job = self.job
        item = dict(name="choice", version="1.0", size=4200)
        with (patch.object(job, "inventory", return_value=[item, dict(item,name="other")]),
              patch.object(job.os, "access", return_value=True), patch.object(job.subprocess, "Popen") as launch):
            for bad in [[], [item,item], [None], [dict(item,version="2")], [dict(item,name="missing")],
                        [dict(item,name="--recursive")], [dict(item,name="name;cmd")]]:
                with self.assertRaises(job.Problem):
                    job.open_removal(bad)
            launch.assert_not_called()
            self.assertEqual(job.open_removal([item]), {"opened":True})
            launch.assert_called_once()
            argv = launch.call_args.args[0]
            self.assertEqual(argv[0],job.KITTY)
            self.assertEqual(argv[-5:],[job.SUDO,job.PACMAN,"-R","--","choice"])
            self.assertNotIn("shell",launch.call_args.kwargs)

    def test_only_local_solid_state_disks(self):
        for name, rotation in (("nvme0n1","0"), ("sda","1"), ("sdb","0"), ("sdb1","0"), ("loop0","0")):
            root = self.home/name
            (root/"queue").mkdir(parents=True)
            (root/"queue/rotational").write_text(rotation)
            (root/"size").write_text("4096")
        disks = self.job.disks(self.home)
        self.assertEqual([d["id"] for d in disks],["nvme0n1","sdb"])
        self.assertEqual(disks[0]["size"],4096*512)

    def test_smart_authorization_and_read_only_flags(self):
        job = self.job
        raw = {"serial_number":"private", "smart_status":{"passed":False}, "power_on_time":{"hours":40},
               "nvme_smart_health_information_log":{"data_units_written":125,"critical_warning":2,
                   "media_errors":4, "percentage_used":104, "available_spare":20}}
        with (patch.object(job, "disks", return_value=[dict(id="nvme0n1")]),
              patch.object(job.os, "access",return_value=True),
              patch.object(job.subprocess, "run",return_value=subprocess.CompletedProcess([],8,json.dumps(raw))) as run):
            for name in ["nvme0n2","/dev/nvme0n1","../sda","-s","nvme0n1p1"]:
                with self.assertRaises(job.Problem):
                    job.inspect(name)
            run.assert_not_called()
            report = job.inspect("nvme0n1")
            self.assertEqual(run.call_args.args[0],
                             [job.PKEXEC,job.SMARTCTL,"-j","-i","-H","-A","-l","error","/dev/nvme0n1"])
            self.assertEqual(report["written"],64_000_000)
            self.assertFalse(report["passed"])
            self.assertEqual((report["hours"],report["errors"],report["used"]),(40,4,104))
            self.assertNotIn("private",json.dumps(report))
            run.return_value = subprocess.CompletedProcess([],126,b"")
            with self.assertRaisesRegex(job.Problem,"polkit"):
                job.inspect("nvme0n1")

    def test_ata_partial_metrics(self):
        report = self.job.smart_report({"ata_smart_attributes":{"table":[
            {"name":"Host_Writes_32MiB","raw":{"value":32}},
            {"name":"Current_Pending_Sector","raw":{"value":1}},
            {"name":"Percent_Lifetime_Remain","raw":{"value":44},"value":56}]}})
        self.assertEqual((report["written"], report["used"], report["pending"]), (1 << 30,44,1))
        self.assertIsNone(report["passed"])
        with self.assertRaises(self.job.Problem):
            self.job.smart_report({})

    def test_tree_bounded_and_totals(self):
        resources = helper("resources")
        folder = self.home / "parent"
        sub = folder / "child"
        sub.mkdir(parents=True)
        for i in range(16):
            (sub / str(i)).write_bytes(b"x"*(i+1)*4096)
        (folder/"loop").symlink_to(self.home, target_is_directory=True)
        os.link(sub/"1",sub/"copy")
        tree = resources.disk_usage(self.home, tree=True)
        plain = resources.disk_usage(self.home)
        self.assertEqual(tree["bytes"],plain["bytes"])
        self.assertNotIn("children",plain["entries"][0])
        branches = tree["entries"][0]["children"]
        self.assertEqual(len(branches),1)
        self.assertEqual(len(branches[0]["children"]),6)
        self.assertEqual(branches[0]["children"][-1]["name"],"")
        self.assertEqual(sum(item["bytes"] for item in branches[0]["children"]),
                         sum((sub/str(i)).stat().st_blocks*512 for i in range(16)))

    def test_appearance_backup_allowed_keys(self):
        backup = helper("backup")
        selection = {"order":["privacy","header"],"hidden":["header"],"compact":True}
        backup.validate({"appearance":{"panelContents":{"power":selection}},
                         "ascii":{"asciiLockMark":True}, "widgets":{"artSigil":3}})
        for bad in [dict(selection,order=["lock"]), dict(selection,hidden=["actions"]),
                    dict(selection,order=["privacy","privacy"]), dict(selection,command="abc"),
                    dict(selection,compact=1), dict(selection,hidden=[{}])]:
            with self.assertRaises(ValueError):
                backup.validate({"appearance":{"panelContents":{"power":bad}}})
        backup.validate({"appearance":{"lightStyle":"average","lightBrightness":65,"lightTempo":"fast",
                                       "lightBrighten":False}})
        backup.validate({"appearance":{"lightStyle":"wallpaper","lightBrighten":True}})
        tuning = dict(red=0, green=150, blue=100, saturation=200, minimum=25)
        backup.validate({"appearance":{"lightStyle":"palette", "lightSlot":1, "lightCalibration":tuning,
                                       "lightNotifications":True, "lightLayout":False, "autoPresentation":True},
                         "ascii":{"asciiMusic":True, "asciiClock":True}})
        for key, value in [("lightStyle", "bad"), ("lightBrightness", 101), ("lightBrightness", True),
                           ("lightSlot",7), ("lightSlot",False), ("lightCalibration",{"red":40}),
                           ("lightCalibration",dict(tuning,blue=151)), ("lightCalibration",dict(tuning,green=True)),
                           ("lightCalibration",dict(tuning,saturation=-1)),("autoPresentation",1),
                           ("lightTempo", "bad"), ("lightBrighten", 1), ("keyboardLight", True)]:
            with self.assertRaises(ValueError):
                backup.validate({"appearance":{key:value}})
        for name in ["asciiPhoto","memoryTracking","keyboardLight","lightHi75","lightAllKeyboards","lightOutput","lightServer"]:
            self.assertFalse(any(name in entries for entries in backup.GROUPS.values()))


def fixture_grid():
    return {"version":1, "cols":64, "rows":24,
            "cells":"".join("f1aeacc" if (x-31)**2+(y-11)**2*3 < 100 else "6dd3667"
                            for y in range(24) for x in range(64))}


class PhotoAndGreeter(TemporaryHome):
    def test_private_grid_exif_no_original_and_bad_replacement(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("python-pillow required")
        photo = helper("saver-photo")
        target = self.home/"state/saver-photo.json"
        source = self.home/"фото 1.jpg"
        fixture = Image.new("RGB",(96,64),(30,150,206))
        exif = Image.Exif()
        exif[274] = 6
        exif[270] = "test metadata"
        fixture.save(source,exif=exif)
        with patch.object(photo,"TARGET",target):
            self.assertEqual(photo.main("set",source.as_uri()),0)
            data = json.loads(target.read_bytes())
            self.assertEqual(set(data),{"version","cols","rows","cells"})
            self.assertEqual(data["rows"],160)
            self.assertLess(data["cols"],190)
            self.assertEqual(len(data["cells"]),data["cols"]*data["rows"]*7)
            self.assertRegex(data["cells"],"^[0-9a-f]+$")
            self.assertEqual(target.stat().st_mode & 0o777,0o600)
            for bad in ["https://invalid.local/image.jpg","file://host/tmp/test.png","relative.png"]:
                with self.assertRaises(ValueError):
                    photo.source_path(bad)
            failed = self.home/"fake.png"
            failed.write_bytes(b"bad photo")
            with self.assertRaises((ValueError,OSError)):
                photo.main("set",failed.as_uri())
            self.assertEqual(json.loads(target.read_bytes()),data)
            self.assertEqual(photo.main("remove"),0)
            self.assertFalse(target.exists())
            self.assertTrue(source.exists())
            self.assertEqual(photo.encode((0,0,0)),"0000000")

    def test_update_only_existing_greeter_and_keep_the_seed(self):
        project = ROOT/"greeter"
        api = runpy.run_path(str(project/"manage"))
        config = self.home/"config.toml"
        dest = self.home/"login"
        current = b'[default_session]\ncommand="unchanged"\nuser="test"\n'
        config.write_bytes(current)
        with (patch.dict(api["main"].__globals__, CONFIG=config, DEST=dest),
              patch.object(os,"geteuid",return_value=0), patch.object(os,"access",return_value=True),
              patch.object(subprocess,"check_output",return_value=b"[{}]")):
            with self.assertRaises(ValueError):
                api["main"]("update")
            self.assertEqual(config.read_bytes(),current)
            self.assertFalse(dest.exists())
            selected = api["switch_command"](current,api["COMMAND"])
            config.write_bytes(selected)
            api["main"]("update","off")
            seed = (dest/"mark-seed").read_bytes()
            self.assertEqual((dest/"MachineMark.qml").read_bytes(),(project/"MachineMark.qml").read_bytes())
            api["main"]("update")
            self.assertEqual((dest/"mark-seed").read_bytes(),seed)
            self.assertEqual((dest/"show-mark").read_text(),"off\n")
            self.assertEqual(config.read_bytes(),selected)

    @unittest.skipUnless(shutil.which("qs"), "Quickshell required")
    def test_photo_assembly_and_gallery_fallback(self):
        env, entry = BENCH["stage"](self.home, settings={"asciiPhoto":True,"asciiLockMark":True},count=0)
        for src in (ROOT/"lock").glob("*"):
            if src.suffix in (".js",".qml") and src.name != "shell.qml":
                shutil.copyfile(src, entry.parent/src.name)
        cache = self.home/"state/kiroshi/saver-photo.json"
        cache.parent.mkdir(parents=True)
        cache.write_text(json.dumps(fixture_grid()))
        saver = entry.parent/"AsciiSaver.qml"
        saver.write_text(saver.read_text().replace("id: saver\n","id: saver\n    property alias testPhoto: photo.item\n"))
        preview = entry.parent/"Preview.qml"
        check = (ROOT/"tests/check-photo.qml").read_text()
        (entry.parent/"PhotoCheck.qml").write_text(check)
        entry.write_text(preview.read_text().replace("id: face\n","id: face\n            PhotoCheck { screenFace: face }\n"))
        log = BENCH["run_scene"](env,entry)
        self.assertIn("Photo check OK",log)

    @unittest.skipUnless(shutil.which("qs"), "Quickshell required")
    def test_greeter_preview_does_not_read_session_preferences(self):
        env, entry = BENCH["stage"](self.home, count=0)
        env["KIROSHI_GREETER_PREVIEW"] = "1"
        folder = self.home/"greeter"
        folder.mkdir()
        shutil.copyfile(ROOT/"greeter/MachineMark.qml",folder/"MachineMark.qml")
        entry = folder/"shell.qml"
        script = (ROOT/"greeter/shell.qml").read_text().replace('"/usr/bin/getent"','"getent"').replace('"/usr/bin/python3"','"python3"')
        BENCH["stub"](self.home/"bin/getent",'echo "demo:x:1000:1000::/home/demo:/bin/bash"')
        BENCH["stub"](self.home/"bin/python3", '''echo '[{"name":"Demo","desktop":"demo","argv":["test"]}]' ''')
        entry.write_text(script.replace("id: loginWindow\n",'''id: loginWindow
        Timer {
            running: true; interval: 320
            onTriggered: {
                if (loginWindow.preview && loginWindow.accounts.length && loginWindow.sessions.length
                    && layout.implicitHeight > 0 && layout.implicitHeight*layout.parent.scale <= loginWindow.height)
                    console.log("Greeter preview OK")
                Qt.quit()
            }
        }
'''))
        self.assertIn("Greeter preview OK", BENCH["run_scene"](env,entry))

    @unittest.skipUnless(shutil.which("qs"), "Quickshell required")
    def test_control_photo_import_preview_and_delete(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("python-pillow required")
        env, entry = BENCH["stage"](self.home, control=True, count=0)
        env["KIROSHI_SECTION"] = "photo"
        photo = self.home/"проба 12.png"
        Image.new("RGB",(24,18),(44,187,153)).save(photo)
        env["TEST_PHOTO"] = photo.as_uri()
        shutil.copyfile(ROOT/"control/saver-photo.py",entry.parent/"saver-photo.py")
        BENCH["stub"](self.home / "bin/python3",'''case "$2" in
    */saver-photo.py) exec /usr/bin/python3 "$@" ;;
esac''')
        art = entry.parent/"ArtSettings.qml"
        art.write_text(art.read_text().replace("id: page\n","id: page\n    property bool testReady: false\n",1)
                       .replace("id: scene\n","id: scene\n                onReadyChanged: page.testReady = ready\n"))
        entry.write_text(entry.read_text().replace("id: win\n",'''id: win
        Timer {
            property int step: 0
            property int ticks: 0
            function find(key) { navigate.destination = key; return navigate.findItem(contentColumn) }
            function check(ok,reason) { if (!ok) throw new Error(reason) }
            running: true; repeat: true; interval: 125
            onTriggered: {
                if (++ticks > 55) { console.error("photo check timed out",step); Qt.quit(); return }
                const artPage = find("artSettings")
                switch (step) {
                case 0:
                    artPage.prepare(Quickshell.env("TEST_PHOTO"))
                    break
                case 1:
                    if (artPage.busy) return
                    check(artPage.exists && artPage.result === "saved","conversion")
                    check(!WidgetPrefs.ascii("asciiPhoto"),"no automatic disclosure")
                    find("previewPhoto").click()
                    break
                case 2:
                    if (!artPage.testReady) return
                    check(artPage.previewing,"separate preview")
                    artPage.previewing = false
                    find("asciiPhoto").click()
                    break
                case 3:
                    check(WidgetPrefs.ascii("asciiPhoto"),"photo opt-in")
                    find("removePhoto").click()
                    check(artPage.removing && artPage.exists,"confirm first")
                    find("removePhoto").click()
                    break
                case 4:
                    if (artPage.busy) return
                    check(!artPage.exists && !WidgetPrefs.ascii("asciiPhoto"),"remove")
                    console.log("Photo import OK")
                    Qt.quit()
                }
                ++step
            }
        }
''',1))
        log = BENCH["run_scene"](env,entry)
        self.assertIn("Photo import OK",log)
        self.assertTrue(photo.exists())
        self.assertFalse((self.home/"state/kiroshi/saver-photo.json").exists())
