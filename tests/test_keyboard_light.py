"""A private SDK peer, synthetic PPM frames and offscreen QML. No real devices or displays."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import runpy
import select
import shutil
import socket
import struct
import subprocess
import tempfile
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))
SPEC = importlib.util.spec_from_file_location("keyboard_light", ROOT / "base/scripts/keyboard-light.py")
light = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(light)
CONFIG = b'{"output":"eDP-1","width":1920,"brightness":80,"tempo":"fast","style":"dominant"}'


class Sampling(unittest.TestCase):
    def test_ppm_first_pixel_can_contain_spaces_and_newlines(self):
        data = bytes((10, 13, 32, 255, 0, 1))
        for header in (b"P6\n2 1\n255\n", b"P6\r\n2 1\r\n255\r\n"):
            self.assertEqual(light.pixels(header + data), data)
        for bad in (b"", b"P3\n1 1\n255\nxyz", b"P6\n2 1\n255\nxx", b"P6\n1 1\n255\nxxxx",
                    b"P6\n0 0\n255\n", b"P6\n1 1\n15\nxyz", b"P6\n400 400\n255\n" + data * 80000):
            with self.assertRaisesRegex(light.Issue, "capture"):
                light.pixels(bad)

    def test_dominant_hue_not_diluted_by_text_or_triggered_by_one_icon(self):
        red = b"\xf0\x10\x10"
        for style in ("average", "dominant"):
            self.assertEqual(light.screen_color(red * 3, style, 100), (240, 16, 16))
            self.assertEqual(light.screen_color(b"\0" * 9, style, 80), (0, 0, 0))
            self.assertEqual(light.screen_color(b"\xff" * 9, style, 80), (204, 204, 204))
        mixed = red * 40 + b"\xe0\xe0\xe0" * 60
        self.assertEqual(light.screen_color(mixed, "dominant", 100), (240, 16, 16))
        self.assertGreater(light.screen_color(mixed, "average", 100)[1], 160)
        self.assertLess(max(light.screen_color(red + b"\0\0\0" * 999, "dominant", 100)), 15)
        blue = b"\x10\x10\xf0"
        before = light.screen_color(red * 500 + blue * 501, "dominant", 100)
        after = light.screen_color(red * 501 + blue * 500, "dominant", 100)
        self.assertLessEqual(max(abs(a-b) for a,b in zip(before, after)), 2)
        self.assertEqual(light.screen_color(b"\x00\xff\x00" * 50, "dominant", 60), (0, 153, 0))
        self.assertEqual(light.screen_color(b"\x00\x00\xff" * 50, "dominant", 60), (0, 0, 153))

    def test_smooth_transition_without_overshoot(self):
        start, target = (0, 244, 0), (255, 0, 1)
        slow = light.smooth(start, target, 0.1, light.TEMPO["soft"][1])
        fast = light.smooth(start, target, 0.1, light.TEMPO["fast"][1])
        self.assertTrue(0 < slow[0] < fast[0] < 255 and 244 > slow[1] > fast[1] > 0)
        for _ in range(80):
            slow = light.smooth(slow, target, 0.1, light.TEMPO["soft"][1])
        self.assertEqual(slow, target)

    def test_prefer_lighter_shades_and_keep_brightness_as_a_cap(self):
        purple = bytes.fromhex("462478")
        for style in ("dominant", "average"):
            self.assertEqual(light.screen_color(purple, style, 100, False), (70, 36, 120))
            self.assertEqual(light.screen_color(purple, style, 100), (100, 51, 171))
            self.assertEqual(light.screen_color(purple, style, 80), (80, 41, 136))
            for level in (10, 55, 100):
                ramp = [light.screen_color(bytes([v]*3), style, level) for v in range(256)]
                self.assertEqual(ramp, sorted(ramp))
                self.assertTrue(all(r == g == b <= round(255*level/100) for r,g,b in ramp))
                for v in range(256):
                    self.assertGreaterEqual(ramp[v][0], round(v*level/100))
                    if v <= 12 or v >= 240:
                        self.assertEqual(ramp[v][0], round(v*level/100))

    def test_lighter_samples_within_dominant_hue_do_not_switch_to_a_bright_icon(self):
        dark = bytes((12, 24, 72))
        bright = bytes((36, 72, 216))
        scene = dark * 900 + bright * 100 + b"\xff\x00\x00"
        old = light.screen_color(scene, "dominant", 100, False)
        new = light.screen_color(scene, "dominant", 100)
        self.assertEqual(old, (18, 36, 108))
        # A brighter blue sample contributes more than a flat gain on the old average.
        self.assertGreater(new[2], light.screen_color(bytes(old), "dominant", 100)[2])
        self.assertAlmostEqual(new[0] / new[2], 1 / 6, delta=0.005)
        self.assertAlmostEqual(new[1] / new[2], 1 / 3, delta=0.005)

    def test_grim_uses_only_one_output_and_an_in_memory_pipe(self):
        config = light.settings(json.loads(CONFIG))
        sample = subprocess.CompletedProcess([], 0, b"P6\n1 1\n255\n\x0a\x14\x1e")
        with patch.object(subprocess, "run", return_value=sample) as run:
            self.assertEqual(light.capture(config), (12, 24, 36))
            self.assertEqual(light.capture(light.settings(dict(config, brighten=False))), (8, 16, 24))
            command, = run.call_args.args
            self.assertEqual(command, ["grim", "-o", "eDP-1", "-s", "0.025000", "-t", "ppm", "-"])
            self.assertEqual(run.call_args.kwargs["stdout"], subprocess.PIPE)
            self.assertGreater(run.call_args.kwargs["timeout"], 0)
        for error, reason in ((FileNotFoundError(), "grim"), (subprocess.TimeoutExpired("grim", 2), "capture")):
            with patch.object(subprocess, "run", side_effect=error), self.assertRaisesRegex(light.Issue, reason):
                light.capture(config)
        for output in ("", "-x", "DP-1\n", "eDP-1;touch", None):
            with self.assertRaises(ValueError):
                light.settings({"output": output})
        clean = light.settings({"output":"DP-2", "width":0, "brightness":True, "start":"yes", "tempo":[]})
        self.assertEqual((clean["width"], clean["brightness"], clean["tempo"], clean["start"]),
                         (1920, 80, "normal", False))


def word(n):
    return struct.pack("<I", n)


def string(label):
    data = label.encode() + b"\0"
    return struct.pack("<H", len(data)) + data


def mode(label, value, colors=b""):
    fields = struct.pack("<12I", value, 1 << 5, 0, 0, 0, 3, 0, 0, 0, 2, 0, 1)
    return string(label) + fields + struct.pack("<H", len(colors)//4) + colors


SAVED = b"\x0a\x1e\x32\0"
DIRECT = mode("Direct", 22)
ORIGINAL = mode("Static", 0, SAVED)


def controller(name="ASUS TUF Laptop Keyboard", kind=5, direct=DIRECT, active=1, color=SAVED, location="usb"):
    meta = b"".join(map(string, ("ASUS", "Asus TUF Device", "1.0", "private-serial", location)))
    zones = struct.pack("<H", 1) + string("Keyboard Backlight zone") + struct.pack("<IIIIH", 0, 1, 1, 1, 0)
    led = struct.pack("<H", 1) + string("Keyboard Backlight LED") + word(0)
    body = (word(kind) + string(name) + meta + struct.pack("<Hi", 2, active) + direct + ORIGINAL
            + zones + led + struct.pack("<H", 1) + color)
    return word(len(body) + 4) + body


def frame(index, code, data=b""):
    return struct.pack("<4sIII", b"ORGB", index, code, len(data)) + data


class SDKFixture:
    """Exercise select and fragmented reads, without needing network access."""
    def __init__(self):
        self.reader, self.writer = os.pipe()
        self.sent = bytearray()

    def reply(self, data):
        os.write(self.writer, data)

    def fileno(self):
        return self.reader

    def sendall(self, data):
        self.sent.extend(data)

    def recv(self, size):
        if not select.select([self], [], [], 0)[0]:
            raise AssertionError("unexpected read")
        return os.read(self.reader, min(7, size))

    def close(self):
        if self.reader is not None:
            os.close(self.reader)
            os.close(self.writer)
            self.reader = None


def outgoing(peer):
    stream = peer.sent.copy()
    records = []
    while stream:
        magic, index, code, size = struct.unpack_from("<4sIII", stream)
        if magic != b"ORGB" or len(stream) < 16 + size:
            raise AssertionError("broken SDK packet")
        records.append((index, code, bytes(stream[16:16+size])))
        del stream[:16+size]
    return records


class Protocol(unittest.TestCase):
    def peer(self, *devices):
        peer = SDKFixture()
        self.addCleanup(peer.close)
        if devices:
            peer.reply(frame(0, 40, word(5)) + frame(0, 0, word(len(devices))) +
                       b"".join(frame(i, 1, data) for i, data in enumerate(devices)))
        return peer

    def test_select_by_type_and_name_update_once_and_restore_original_mode(self):
        conn = self.peer(controller(kind=6), controller("Other keyboard"), controller())
        client = light.OpenRGB(conn)
        client.detect()
        client.update((15, 32, 255))
        client.update((15, 32, 255))
        client.close()
        self.assertEqual(outgoing(conn), [
            (0, 40, word(3)), (0, 50, b"Revelation Shell\0"), (0, 0, b""),
            (0, 1, word(3)), (1, 1, word(3)), (2, 1, word(3)),
            (2, 1101, word(8+len(DIRECT)) + word(0) + DIRECT),
            (2, 1050, word(10) + b"\x01\0\x0f\x20\xff\0"),
            (2, 1050, word(10) + b"\x01\0" + SAVED),
            (2, 1101, word(8+len(ORIGINAL)) + word(1) + ORIGINAL)])

    def test_openrgb_1_1_tuf_laptop_and_duplicate_controller(self):
        # The same WMI keyboard can appear as both local and remote in OpenRGB.
        laptop = controller(kind=19, location="/sys/devices/platform/asus-nb-wmi/leds/asus::kbd_backlight")
        self.assertIsNone(light.keyboard(controller("Other laptop", kind=19), 0))
        self.assertIsNone(light.keyboard(controller("ASUS TUF Gaming M3", kind=19), 0))
        for copies in (1, 2):
            with self.subTest(copies=copies):
                conn = self.peer()
                conn.reply(frame(0, 40, word(6)) + frame(0, 0, word(copies)) + frame(0, 1, laptop))
                client = light.OpenRGB(conn)
                client.detect()
                self.assertEqual(client.device.name, "ASUS TUF Laptop Keyboard")
                self.assertEqual(client.device.count, 1)
                client.update((8, 99, 151))
                client.close()
                packets = outgoing(conn)
                self.assertTrue(all(index == 0 for index, _, _ in packets))
                self.assertEqual([code for _, code, _ in packets], [40, 50, 0, 1, 1101, 1050, 1050, 1101])
                self.assertEqual(packets[5][2][-4:], b"\x08\x63\x97\0")
                self.assertEqual(packets[6][2][-4:], SAVED)

    def test_owned_server_gets_a_read_barrier_after_restore(self):
        conn = self.peer(controller())
        client = light.OpenRGB(conn)
        client.detect()
        client.update((10, 90, 200))
        send = conn.sendall

        def ack(packet):
            send(packet)
            if packet == frame(0, 0):
                conn.reply(frame(0, 0, word(1)))

        with patch.object(conn, "settimeout", create=True) as timeout, patch.object(conn, "sendall", ack):
            client.close(managed=True)
            timeout.assert_called_once()
        self.assertEqual([p[1] for p in outgoing(conn)][-3:], [1050, 1101, 0])

    def test_direct_mode_and_hotplug_never_write_to_a_stale_index(self):
        conn = self.peer(controller("ASUS TUF Keyboard", active=0))
        client = light.OpenRGB(conn)
        client.detect()
        client.update((1, 2, 3))
        conn.reply(frame(0, 100))
        with self.assertRaisesRegex(light.Issue, "detecting"):
            client.update((4, 5, 6))
        client.close()
        self.assertEqual([p[1] for p in outgoing(conn)], [40, 50, 0, 1, 1050])

    def test_hotplug_reuses_the_baseline_only_for_the_same_unchanged_keyboard(self):
        last = b"\x10\x20\x30\0"
        other = b"\x70\x80\x90\0"
        for location, color, resume in [("usb", last, True), ("usb", other, False), ("usb2", last, False)]:
            with self.subTest(location=location, color=color):
                first = self.peer(controller())
                second = self.peer(controller(kind=6), controller(active=0, color=color, location=location))
                service = light.Light()
                service.configure(CONFIG)
                fd, writer = os.pipe()
                self.addCleanup(os.close, fd)
                self.addCleanup(os.close, writer)
                with patch.object(service.server, "connection", side_effect=[first, second]), \
                        patch.object(light, "capture", return_value=(100, 110, 120)), \
                        contextlib.redirect_stdout(io.StringIO()):
                    service.step(fd)
                    service.rgb.update(tuple(last[:3]))
                    first.reply(frame(0, 100))
                    service.disconnect()
                    service.step(fd)
                    service.close()
                self.assertEqual(outgoing(first)[-1], (0, 1050, word(10) + b"\x01\0" + last))
                writes = [p for p in outgoing(second) if p[1] >= 1000]
                self.assertTrue(all(index == 1 for index, _, _ in writes))
                if resume:
                    self.assertEqual(writes[-2], (1, 1050, word(10) + b"\x01\0" + SAVED))
                    self.assertEqual(writes[-1], (1, 1101, word(8+len(ORIGINAL)) + word(1) + ORIGINAL))
                else:
                    self.assertTrue(all(code == 1050 for _, code, _ in writes))
                    self.assertEqual(writes[-1], (1, 1050, word(10) + b"\x01\0" + color))

    def test_incompatible_devices_invalid_lengths_and_versions_never_change_lighting(self):
        for dev, code in [(controller("Other"), "keyboard"), (controller(kind=6), "keyboard"),
                          (controller(direct=mode("Breathing", 1)), "mode"), (controller()[:-1], "protocol"),
                          (controller(active=-1), "mode"), (word(10) + word(5) + b"\xff\xff", "protocol")]:
            conn = self.peer(dev)
            client = light.OpenRGB(conn)
            with self.assertRaisesRegex(light.Issue, code):
                client.detect()
            client.close()
            self.assertEqual([p[1] for p in outgoing(conn)], [40, 50, 0, 1])
        for packet in (frame(0, 40, word(2)), frame(3, 40), frame(0, 40)[:12] + word(2**30), frame(0, 1)):
            conn = self.peer()
            conn.reply(packet)
            client = light.OpenRGB(conn)
            with self.assertRaisesRegex(light.Issue, "protocol"):
                client.detect()
            client.close()
            self.assertEqual(outgoing(conn), [(0, 40, word(3))])

    def test_stop_during_grim_discards_frame_and_quits_without_writes(self):
        conn = self.peer(controller())
        fd, writer = os.pipe()
        self.addCleanup(os.close, fd)
        self.addCleanup(os.close, writer)
        os.write(writer, CONFIG + b"\n")
        service = light.Light()

        def pause(_):
            os.write(writer, b"stop\n")
            return 255, 0, 255

        with patch.object(service.server, "connection", return_value=conn), patch.object(light, "capture", pause):
            service.run(fd)
            service.close()
        self.assertEqual([p[1] for p in outgoing(conn)], [40, 50, 0, 1])

    def test_reconnect_eco_and_reconfigure_when_colour_is_unchanged(self):
        conn = self.peer(controller())
        again = self.peer(controller())
        fd, writer = os.pipe()
        self.addCleanup(os.close, fd)
        self.addCleanup(os.close, writer)
        service = light.Light()
        reports = io.StringIO()
        with patch.object(service.server, "connection", side_effect=[conn, again]), \
                patch.object(light, "capture", return_value=tuple(SAVED[:3])) as capture, \
                contextlib.redirect_stdout(reports):
            service.configure(CONFIG)
            service.step(fd)
            service.configure(b'{"output":"eDP-1","eco":true}')
            service.step(fd)
            self.assertGreater(service.next_step - time.monotonic(), 1.3)
            service.disconnect()
            service.step(fd)
            self.assertEqual(capture.call_count, 3)
            service.close()
        data = [json.loads(line) for line in reports.getvalue().splitlines()]
        self.assertEqual([d["color"] for d in data], ["#0a1e32"] * 2)
        self.assertNotIn("private-serial", reports.getvalue())
        for peer in (conn, again):
            self.assertEqual([p[1] for p in outgoing(peer)][-4:], [1101, 1050, 1050, 1101])

    def test_start_only_own_loopback_server_and_leave_existing_gui_alone(self):
        manager = light.Server()
        with patch.object(socket, "create_connection", side_effect=ConnectionRefusedError), \
                patch.object(light.shutil, "which", return_value="/usr/bin/openrgb"), \
                patch.object(light, "gui_running", return_value=True) as gui, patch.object(subprocess, "Popen") as launch:
            with self.assertRaisesRegex(light.Issue, "server"):
                manager.connection(False)
            with self.assertRaisesRegex(light.Issue, "gui"):
                manager.connection(True)
            launch.assert_not_called()
            gui.return_value = False
            launch.return_value.poll.return_value = None
            for _ in range(2):
                with self.assertRaisesRegex(light.Issue, "starting"):
                    manager.connection(True)
            launch.assert_called_once()
            self.assertEqual(launch.call_args.args[0][:7],
                             ["/usr/bin/openrgb", "--noautoconnect", "--server",
                              "--server-host", "127.0.0.1", "--server-port", "6742"])
            manager.close()
            launch.return_value.terminate.assert_called_once()
        with patch.object(socket, "create_connection") as connect, patch.object(subprocess, "Popen") as launch:
            self.assertIs(manager.connection(True), connect.return_value)
            self.assertEqual(connect.call_args.args[0], ("127.0.0.1", 6742))
            manager.close()
            launch.assert_not_called()

    def test_relaunch_after_server_crash_but_never_spin_on_failed_start(self):
        manager = light.Server()
        with patch.object(socket, "create_connection", side_effect=ConnectionRefusedError) as connect, \
                patch.object(light.shutil, "which", return_value="/usr/bin/openrgb"), \
                patch.object(light, "gui_running", return_value=False), patch.object(subprocess, "Popen") as launch:
            launch.return_value.poll.return_value = None
            with self.assertRaisesRegex(light.Issue, "starting"):
                manager.connection(True)
            connect.side_effect = None
            self.assertIs(manager.connection(True), connect.return_value)
            connect.side_effect = ConnectionRefusedError
            launch.return_value.poll.return_value = 1
            with self.assertRaisesRegex(light.Issue, "server"):
                manager.connection(True)
            manager.started -= 60
            with self.assertRaisesRegex(light.Issue, "starting"):
                manager.connection(True)
            manager.started -= 60
            with self.assertRaisesRegex(light.Issue, "server"):
                manager.connection(True)
            self.assertEqual(launch.call_count, 2)
            manager.close()


@unittest.skipUnless(shutil.which("qs"), "Quickshell required")
class LightingScene(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)

    def test_shell_privacy_single_worker_hotplug_and_power_saving(self):
        env, entry = BENCH["stage"](self.home, count=0)
        lamp = entry.parent / "ScreenLighting.qml"
        screens = '[{name:"eDP-1",width:1920},{name:"DP-1",width:2560}]'
        lamp.write_text(lamp.read_text().replace("Quickshell.screens", screens).replace("|| Ui.focusedScreen ", ""))
        tools = entry.parent / "ToolWindows.qml"
        tools.write_text(tools.read_text().replace("id: hub\n", """id: hub
    property alias testLamp: lighting
    property alias testFeed: windows
    property alias testApi: api
""", 1).replace('target: "kiroshiTools"', 'id: api; target: "kiroshiTools"'))
        BENCH["stub"](self.home / "bin/python3", r'''
case "$2" in
    */keyboard-light.py)
        echo started >> "$HOME/light.log"
        while IFS= read -r line; do
            echo "$line" >> "$HOME/light.log"
            case "$line" in
                stop) break ;;
                retry) continue ;;
                *'"output":"DP-1"'*) output=DP-1 ;;
                *) output=eDP-1 ;;
            esac
            printf '{"state":"sync","color":"#7952db","output":"%s"}\n' "$output"
        done ;;
esac''')
        shutil.copy(ROOT / "tests/check-keyboard-light.qml", entry.parent / "LightCheck.qml")
        entry.write_text(entry.read_text().replace("ToolWindows {}",
                         "ToolWindows { id: hub }\n    LightCheck { hub: hub }"))
        self.assertIn("Keyboard sync lifecycle passed", BENCH["run_scene"](env, entry))
        log = (self.home / "light.log").read_text().splitlines()
        self.assertEqual(log.count("started"), 6)
        self.assertEqual(log.count("stop"), 6)
        self.assertEqual(log.count("retry"), 1)
        configs = [json.loads(line) for line in log if line.startswith("{")]
        self.assertEqual(configs[0], {"output":"eDP-1", "width":1920, "style":"dominant",
                                      "tempo":"normal", "brightness":80, "brighten":True, "start":True, "eco":False})
        self.assertEqual(configs[-1], {"output":"DP-1", "width":2560, "style":"average",
                                       "tempo":"soft", "brightness":55, "brighten":False, "start":False, "eco":False})
        self.assertNotIn("unplugged", str(configs))

    def test_control_navigation_language_choices_status_and_retry(self):
        env, entry = BENCH["stage"](self.home, control=True, count=0, settings={"language":"en"})
        env["KIROSHI_SECTION"] = "openrgb"
        BENCH["stub"](self.home / "bin/qs", r'''
case "$6" in
    keyboardLight)
        echo "$7" >> "$HOME/query.log"
        if [ "$7" = retry ]; then
            echo '{"state":"sync","device":"ASUS TUF Laptop Keyboard","output":"DP-1","color":"#7755ed"}'
        else
            echo '{"state":"server"}'
        fi ;;
esac''')
        panel = entry.parent / "KeyboardLighting.qml"
        panel.write_text(panel.read_text().replace("Quickshell.screens.map(s => s.name)", '["eDP-1", "DP-1"]'))
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        Timer {
            property int step: 0
            interval: 260
            running: true
            repeat: true
            function find(name) {
                navigate.destination = name
                return navigate.findItem(contentColumn)
            }
            function check(value, label) { if (!value) { Qt.quit(); throw new Error(label) } }
            onTriggered: {
                if (step > 4) { Qt.quit(); return }
                const page = find("jump-openrgb")
                const status = find("keyboardLightStatus")
                const tempo = find("keyboardLightTempo")
                switch(step++) {
                case 0:
                    check(win.page === 1 && page && status.text.startsWith("Off"), "openrgb navigation")
                    check(tempo.currentText === "Normal", "initial tempo " + tempo.currentText)
                    find("keyboardLightScreen").activated(2)
                    find("keyboardLightStyle").activated(1)
                    tempo.activated(2)
                    const slider = find("keyboardLightBrightness")
                    slider.value = 45
                    slider.moved()
                    check(find("keyboardLightBrighten").checked, "lighter shades by default")
                    find("keyboardLightBrighten").click()
                    find("keyboardLightServer").click()
                    find("keyboardLightToggle").click()
                    break
                case 1:
                    check(page.active && status.text.includes("127.0.0.1:6742"), "server help " + status.text)
                    find("retryKeyboardLight").click()
                    break
                case 2:
                    check(page.hex === "#7755ed" && status.text.includes("DP-1"), "preview " + status.text)
                    WidgetPrefs.save("language","ru")
                    break
                case 3:
                    check(tempo.currentText === "Быстро", "translate tempo " + tempo.currentText)
                    check(find("keyboardLightStyle").currentText === "Средний цвет", "style")
                    check(find("keyboardLightScreen").currentText === "DP-1", "output")
                    check(!find("keyboardLightBrighten").checked
                          && find("keyboardLightBrighten").text.includes("светлые"), "lighter shades preference")
                    WidgetPrefs.save("powerMode","ultra")
                    break
                case 4:
                    check(!page.hex && status.text.includes("энергосбережение"), "paused")
                    find("keyboardLightToggle").click()
                    check(!page.active && status.text.startsWith("Выключено"), "turn off")
                    console.log("Keyboard controls passed")
                    Qt.quit()
                }
            }
        }
""", 1))
        self.assertIn("Keyboard controls passed", BENCH["run_scene"](env, entry))
        prefs = json.loads((self.home / "kiroshi-control.json").read_text())
        self.assertEqual((prefs["lightTempo"], prefs["lightOutput"], prefs["lightStyle"]), ("fast", "DP-1", "average"))
        self.assertEqual((prefs["keyboardLight"], prefs["lightServer"], prefs["lightBrightness"]), (False, False, 45))
        self.assertIs(prefs["lightBrighten"], False)
        self.assertEqual((self.home / "query.log").read_text().splitlines(), ["status", "retry"])


if __name__ == "__main__":
    unittest.main()
