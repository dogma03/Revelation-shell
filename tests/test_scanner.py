"""Exercise the real local decoders on synthetic data, never the user session."""
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image, ImageDraw, ImageFont


def load():
    path = Path(__file__).resolve().parents[1] / "base/scripts/screen-tools.py"
    spec = importlib.util.spec_from_file_location("scanner", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


scanner = load()


class Scanner(unittest.TestCase):
    def setUp(self):
        fd = os.memfd_create("test-frame", os.MFD_CLOEXEC)
        self.addCleanup(os.close, fd)
        self.frame = Path(f"/proc/{os.getpid()}/fd/{fd}")
        # Never run wl-copy in a test.
        guard = patch.object(scanner, "copy")
        self.copied = guard.start()
        self.addCleanup(guard.stop)

    def test_geometry(self):
        self.assertEqual(scanner.region("-1280,-4 42x16"), (-1280, -4, 42, 16))
        for value in ("", "1,1 0x15", "1,2 10x10; anything", "0,0 50000x50000"):
            with self.assertRaises(scanner.ToolError):
                scanner.region(value)

    def test_pixel(self):
        im = Image.new("RGB", (80, 40), "#000000")
        im.putpixel((79, 39), (10, 32, 255))
        im.save(self.frame, format="PNG")
        self.assertEqual(scanner.operate(self.frame, "color 1 1"), "#0A20FF")
        self.copied.assert_called_once_with(b"#0A20FF")
        with self.assertRaises(scanner.ToolError):
            scanner.operate(self.frame, "color nan 0.1")

    @unittest.skipUnless(shutil.which("qrencode") and shutil.which("zbarimg"), "QR utilities")
    def test_qr(self):
        data = "Revelation test 42"
        self.frame.write_bytes(subprocess.check_output(["qrencode", "-s", "7", "-o", "-", data]))
        self.assertEqual(scanner.operate(self.frame, "qr"), "qr")
        self.copied.assert_called_once_with(data.encode())

    @unittest.skipUnless(shutil.which("tesseract") and shutil.which("fc-match"), "OCR utilities")
    def test_ocr(self):
        languages = subprocess.check_output(["tesseract", "--list-langs"], text=True)
        if not {"eng", "rus"}.issubset(languages.splitlines()):
            self.skipTest("Needs Russian and English language data")
        font = subprocess.check_output(["fc-match", "-f", "%{file}", "DejaVu Sans"], text=True)
        im = Image.new("RGB", (760, 120), "white")
        ImageDraw.Draw(im).text((20, 15), "REVELATION   Привет 42", font=ImageFont.truetype(font, 56), fill="black")
        im.save(self.frame, format="PNG")
        scanner.operate(self.frame, "text")
        words = self.copied.call_args.args[0].decode().split()
        self.assertEqual(words, ["REVELATION", "Привет", "42"])

    def test_cancelled_region_never_calls_grim(self):
        with patch.object(scanner, "run", return_value=b"") as run, patch.object(scanner, "emit") as emit:
            scanner.capture("scan", "#112233", "screen", -1)
            self.assertEqual(run.call_count, 1)
            self.assertEqual(run.call_args.args[0][0], "slurp")
            emit.assert_not_called()
            self.copied.assert_not_called()
