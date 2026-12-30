"""DDC, held disk blocks and the scrolling screenshot pipeline, without real hardware."""
import importlib.util
import io
import os
from pathlib import Path
import random
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(ROOT / "tools/benchmark-shell.py")


def load(path):
    spec = importlib.util.spec_from_file_location(Path(path).stem, ROOT / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ddc = load("control/ddc.py")
files = load("control/resources.py")
capture = load("base/scripts/screen-tools.py")

DISPLAYS = """Invalid display
   I2C bus: /dev/i2c-9
Display 1
   I2C bus: /dev/i2c-1
   DRM connector: card0-eDP-1
   Monitor: ABC:Internal:0
Display 2
   I2C bus: /dev/i2c-3
   DRM connector: card1-HDMI-A-1
   Monitor: DEL:U3818DW:123ABC
Display 3
   I2C bus: /dev/i2c-6
   DRM connector: card1-DP-2
   Monitor: AOC:Test:123XYZ
"""
CAPS = "(prot(monitor)vcp(10 12 14(01 60) 60(0f 11 0F) D6(01 04)))"


def document(width, height):
    return Image.frombytes("RGB", (width, height), random.Random(53).randbytes(width * height * 3))


@unittest.skipUnless(shutil.which("qs"), "Quickshell")
class UtilityScenes(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / "bin"

    def test_control(self):
        env, entry = BENCH["stage"](self.home, control=True, count=0, settings={"language": "ru"})
        env["KIROSHI_SECTION"] = "ddc"
        env["PYTHON"] = sys.executable
        shutil.copy(ROOT / "control/ddc.py", entry.parent)
        BENCH["stub"](self.bin / "python3", r'''
case "$2" in
    */ddc.py) exec "$PYTHON" "$@" ;;
    */resources.py) if [ "$3" = deleted ]; then
        echo '{"bytes":4096,"count":1,"denied":0,"rows":[{"path":"/log","bytes":4096,"count":1,"holders":[{"name":"test","pid":43}]}]}'
    fi ;;
esac''')
        BENCH["stub"](self.bin / "ddcutil", '''
echo "$@" >> "$HOME/ddc.log"
case "$1" in
    detect) echo '%s' ;;
    getvcp) echo "VCP 10 C 30 100"
        if [ "$3" = --terse ]; then exit 0; fi
        if [ "$7" = 6 ]; then
            echo "VCP 12 C 123 255"
            echo "VCP 60 SNC x0f"
        else
            echo "VCP 12 ERR"
            exit 1
        fi ;;
    capabilities) echo '%s' ;;
    setvcp) exit 0 ;;
    *) exit 1 ;;
esac''' % (DISPLAYS, CAPS))
        shutil.copy(ROOT / "tests/check-utilities.qml", entry.parent / "PageCheck.qml")
        entry.write_text(entry.read_text().replace("id: win\n", """id: win
        PageCheck { host: win; navigation: navigate; column: contentColumn }
""", 1))
        self.assertIn("Control utilities passed", BENCH["run_scene"](env, entry))
        log = (self.home / "ddc.log").read_text().splitlines()
        self.assertEqual([line for line in log if line.startswith("setvcp")],
                         ["setvcp 10 68 --bus 6 --verify", "setvcp 60 0x11 --bus 6 --noverify"])

    def test_scroll_to_clipboard(self):
        env, entry = BENCH["stage"](self.home, count=0, screen=(1080, 720))
        (entry.parent / "scripts").mkdir()
        shutil.copy(ROOT / "base/scripts/screen-tools.py", entry.parent / "scripts")
        shutil.copy(ROOT / "tests/check-scrollshot.qml", entry)
        env["PYTHON"] = sys.executable
        BENCH["stub"](self.bin / "python3", 'case "$2" in */screen-tools.py) exec "$PYTHON" "$@" ;; esac')
        BENCH["stub"](self.bin / "slurp", 'echo "35,0 460x720"')
        BENCH["stub"](self.bin / "wl-copy", '/bin/cat > "$HOME/copied.png"')
        BENCH["stub"](self.bin / "grim", '''
[ "$2" = "35,0 460x720" ] && [ "$4" = ppm ] || exit 1
n=0
if [ -f "$HOME/n" ]; then read -r n < "$HOME/n"; fi
if [ "$n" -lt 3 ]; then echo $((n+1)) > "$HOME/n"; fi
/bin/cat "$HOME/$n.ppm"''')
        source = document(460, 1190)
        for i, offset in enumerate((0, 270, 270, 470)):
            page = source.crop((0, offset, 460, offset + 720))
            if i:  # A full-height selection leaves no room for the control strip.
                page.paste((1, 2, 3), (0, 0, 460, 49))
            page.save(self.home / f"{i}.ppm")
        self.assertIn("Scroll capture passed", BENCH["run_scene"](env, entry))
        with Image.open(self.home / "copied.png") as png:
            self.assertEqual(png.size, source.size)
            self.assertIsNone(ImageChops.difference(png, source).getbbox())


class MonitorTests(unittest.TestCase):
    def test_identity_and_capabilities(self):
        devices = ddc.parse_displays(DISPLAYS)
        self.assertEqual([d["bus"] for d in devices], [3, 6])
        self.assertIn("HDMI-A-1", devices[0]["name"])
        self.assertNotIn("123ABC", str(devices))
        self.assertEqual(ddc.sources(CAPS), [15, 17])
        self.assertEqual(ddc.sources("vcp(14(60 11) 60)"), [])
        levels, source = ddc.features("VCP 10 C 60 100\nVCP 12 C 50 20\nVCP 60 CNC x00 x00 x00 x11")
        self.assertEqual(list(levels), ["10"])
        self.assertEqual(source, 17)
        self.assertEqual(ddc.features("VCP 60 SNC x0f")[1], 15)
        self.assertEqual(ddc.features("VCP 10 ERR\nVCP 12 C 0 0\nVCP 60 ERR"), ({}, None))

    def test_stale_identity_and_invalid_settings_never_write(self):
        key = ddc.parse_displays(DISPLAYS)[0]["key"]
        with patch.object(ddc, "invoke", return_value=DISPLAYS.replace("123ABC", "456")) as call:
            with self.assertRaisesRegex(ddc.Failure, "changed"):
                ddc.command(["set", key, "10", "10"])
            self.assertEqual(call.call_count, 1)
        with patch.object(ddc, "invoke", return_value=DISPLAYS + CAPS + "\nVCP 10 C 2 80\n") as call:
            for code, value in (("10", "81"), ("12", "1"), ("60", "18"), ("D6", "01"), ("10", "-1")):
                with self.subTest(code=code, value=value), self.assertRaises(ddc.Failure):
                    ddc.command(["set", key, code, value])
            ddc.command(["set", key, "10", "2"])
            self.assertFalse(any(c.args[0] == "setvcp" for c in call.call_args_list))

    def test_partial_read_and_diagnostics(self):
        with patch.object(ddc, "invoke", side_effect=[DISPLAYS, ddc.Failure("timeout")]):
            reply = ddc.command(["scan"])
            self.assertEqual(reply["error"], "timeout")
            self.assertEqual(len(reply["devices"]), 2)
        with patch.object(ddc, "invoke", side_effect=["VCP 10 C 53 110", ddc.Failure("io")]):
            info = ddc.read_display(3)
            self.assertEqual(info["levels"][0]["maximum"], 110)
            self.assertEqual(info["inputs"], [])
        with patch.object(ddc.subprocess, "run", side_effect=FileNotFoundError):
            with self.assertRaisesRegex(ddc.Failure, "missing"):
                ddc.command(["scan"])
        failed = subprocess.CompletedProcess([], 1, "No displays found", "Permission denied")
        with patch.object(ddc.subprocess, "run", return_value=failed):
            with self.assertRaisesRegex(ddc.Failure, "access"):
                ddc.command(["scan"])


class DeletedFileTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.proc = self.home / "proc"
        (self.proc / "self").mkdir(parents=True)
        self.mounts = self.proc / "self/mountinfo"
        self.mounts.write_text("")
        for pid in ("59", "101"):
            process = self.proc / pid
            process.mkdir()
            (process / "comm").write_text("app" + pid)
            (process / "fd").symlink_to("/proc/self/fd")
        (self.proc / "67").mkdir()  # Process gone when the fd directory is opened.

    def create(self, name):
        stream = (self.home / name).open("wb")
        self.addCleanup(stream.close)
        stream.seek(1 << 24)
        stream.write(b"hello")
        stream.flush()
        return stream

    def scan(self, **kwargs):
        return files.deleted_files(self.proc, **kwargs)

    def test_deduplicates_allocated_blocks_and_releases(self):
        data = self.create("данные")
        extra = os.fdopen(os.dup(data.fileno()), "wb")
        self.addCleanup(extra.close)
        os.unlink(data.name)
        stats = os.fstat(data.fileno())
        report = self.scan()
        self.assertEqual(report["count"], 1)
        self.assertEqual(report["bytes"], stats.st_blocks * 512)
        self.assertLess(report["bytes"], stats.st_size)
        row = report["rows"][0]
        self.assertEqual(row["path"], data.name)
        self.assertEqual(row["holders"], [{"pid": 59, "name": "app59"}, {"pid": 101, "name": "app101"}])
        data.close()
        self.assertEqual(self.scan()["count"], 1)
        extra.close()
        self.assertEqual(self.scan()["count"], 0)

    def test_real_suffix_remaining_link_volatile_files_and_limit(self):
        self.create("literal (deleted)")
        held = self.create("original")
        remaining = self.home / "still-linked"
        os.link(held.name, remaining)
        os.unlink(held.name)
        with os.fdopen(os.memfd_create("hidden"), "wb") as memory:
            memory.write(b"private")
            memory.flush()
            self.assertEqual(self.scan()["count"], 0)
        remaining.unlink()
        second = self.create("more")
        os.unlink(second.name)
        self.assertEqual(self.scan(limit=1)["count"], 2)
        self.assertEqual(len(self.scan(limit=1)["rows"]), 1)
        device = os.fstat(held.fileno()).st_dev
        self.mounts.write_text(f"32 24 {os.major(device)}:{os.minor(device)} / /tmp rw - tmpfs tmpfs rw\n")
        self.assertEqual(self.scan()["count"], 0)


class ScrollingTests(unittest.TestCase):
    def test_fractional_scaling_and_separate_log_pages(self):
        content = Image.new("RGB", (930, 1500), "#e8e8e8")
        draw = ImageDraw.Draw(content)
        for y in range(0, 1500, 22):
            draw.text((30, y), str(y)+" ... some text", fill="#222")

        for factor in (1, 1.25, 1.5):
            size = (930, int(577*factor))

            def sample(y):
                image = content.crop((0, y, 930, y+577)).resize(size, Image.Resampling.BILINEAR)
                return capture.scroll_signature(image)

            with self.subTest(factor=factor):
                first = sample(0)
                result = capture.scroll_match(first, sample(178), 0, 0)
                self.assertIsInstance(result, tuple)
                self.assertAlmostEqual(result[0], 178*factor, delta=1)
                for position in (650, 844, 901):
                    self.assertIsInstance(capture.scroll_match(first, sample(position), 0, 0), str)

    def test_overlap_recovery_static_edges_and_reverse(self):
        source = document(320, 1400)

        def frame(y):
            page = source.crop((0, y, 320, y + 480))
            page.paste((11, 12, 13), (0, 0, 320, 32))
            page.paste((105, 112, 114), (0, 462, 320, 480))
            return page

        output = io.BytesIO()
        shot = capture.ScrollShot(output, frame(0))
        for offset, status in ((0, "still"), (150, "added"), (620, "overlap"), (40, "back"),
                               (380, "added"), (388, "added"), (572, "added")):
            self.assertEqual(shot.append(frame(offset)), status, offset)
        shot.finish()
        expected = source.crop((0, 0, 320, 1052))
        expected.paste((11, 12, 13), (0, 0, 320, 32))
        expected.paste((105, 112, 114), (0, 1034, 320, 1052))
        with Image.open(output) as image:
            self.assertEqual(image.size, expected.size)
            self.assertIsNone(ImageChops.difference(image, expected).getbbox())

    def test_repeats_limits_and_geometry(self):
        source = document(100, 420)
        page = source.crop((0, 0, 100, 130))
        output = io.BytesIO()
        shot = capture.ScrollShot(output, page)
        self.assertEqual(shot.append(source), "changed")
        self.assertEqual(shot.append(source.crop((0, 270, 100, 400))), "overlap")
        second = source.crop((0, 46, 100, 176))
        second.paste((0, 0, 0), (0, 0, 100, 49))
        with patch.object(capture, "MAX_PIXELS", 15000):
            self.assertEqual(shot.append(second, 49), "limit")
        self.assertEqual(shot.append(second, 49), "added")
        self.assertEqual(shot.append(second, 49), "still")
        shot.finish()
        with Image.open(output) as image:
            self.assertEqual(image.size, (100, 176))
            self.assertIsNone(ImageChops.difference(image, source.crop((0, 0, 100, 176))).getbbox())
        repeated = Image.new("RGB", (100, 480))
        band = source.crop((0, 0, 100, 24))
        for row in range(0, 480, 24):
            repeated.paste(band, (0, row))
        shot = capture.ScrollShot(io.BytesIO(), repeated)
        self.assertEqual(shot.append(ImageChops.offset(repeated, 0, 10)), "overlap")

    def test_cancel_and_partial_result_on_capture_failure(self):
        def mock_grim(args, output, timeout):
            if stream.tell():
                raise capture.ToolError("grim")
            document(128, 256).save(output, "PPM")

        for actions, finished in (("close\n", False), ("", False), ("next 0\ndone\n", True)):
            with self.subTest(actions=actions), tempfile.TemporaryFile() as fd:
                stream = io.StringIO(actions)
                state = dict(w=128, h=256, x=0, y=18)
                with patch.object(capture, "run", mock_grim), patch.object(capture, "emit"), patch.object(sys, "stdin", stream):
                    self.assertEqual(capture.scroll_capture([], state, fd.fileno()), finished)
                if finished:
                    self.assertEqual(state["lastStatus"], "failed")
                    with Image.open(fd) as image:
                        self.assertEqual(image.size, (128, 256))
                else:
                    self.assertNotIn("longShot", state)
