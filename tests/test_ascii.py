"""Offline tests of the ASCII settings and the small system adapters."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


def module(path):
    spec = importlib.util.spec_from_file_location(Path(path).stem, ROOT / path)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


boot = module("base/scripts/ascii-boot.py")
weather = module("base/scripts/ascii-weather.py")
keys = module("control/brightness-keys.py")
backup = module("control/backup.py")


class Weather(unittest.TestCase):
    def test_bad_city_makes_no_request(self):
        with patch.object(weather, "fetch") as fetch:
            for place in ("", "x", " " * 90, "bad\ncity", "y" * 81):
                self.assertEqual(weather.observation(place, "ru"), {"error": "city"})
            fetch.assert_not_called()

    def test_missing_place(self):
        with patch.object(weather, "fetch", return_value={}) as fetch:
            self.assertEqual(weather.observation("Test", "en"), {"error": "city"})
            fetch.assert_called_once_with(weather.SEARCH, name="Test", count=1, language="en")

    def test_snow(self):
        search = {"results": [{"name": "Город", "latitude": 44.1, "longitude": 20.2}]}
        current = {"current": {"temperature_2m": -7.3, "weather_code": 71, "is_day": 0}}
        with patch.object(weather, "fetch", side_effect=[search, current]) as fetch:
            self.assertEqual(weather.observation(" Город ", "ru"),
                             {"place": "Город", "temperature": -7, "code": 71, "day": False})
            self.assertEqual(fetch.call_count, 2)
            self.assertEqual(fetch.call_args.kwargs["longitude"], 20.2)
            self.assertNotIn("name", fetch.call_args.kwargs)

    def test_missing_temperature(self):
        search = {"results": [{"name": "City", "latitude": 10, "longitude": -20}]}
        with patch.object(weather, "fetch", side_effect=[search, {"current": {"temperature_2m": None}}]):
            with self.assertRaises(TypeError):
                weather.observation("City", "en")


class Brightness(unittest.TestCase):
    def test_shortcuts_installed_before_rename(self):
        for transform in (keys.edit, keys.tool_edit):
            for newline in ("\n", "\r\n"):
                original = "# local bindings" + newline
                current = transform(original, "add")[0]
                for count in (1, -1):
                    previous = current.replace("# Revelation ", "# Kiroshi ", count)
                    self.assertNotEqual(previous, current)
                    self.assertEqual(transform(previous, "status")[1], "remove")
                    self.assertEqual(transform(previous, "add")[0], previous)
                    self.assertEqual(transform(previous, "remove")[0], original)

    def test_no_duplicate_shortcuts_or_lost_comments(self):
        for original in ("", "# note\n", "# note", "# note\r\n",
                         "bind=NONE,XF86MonBrightnessUp,spawn,user-command\n"):
            with self.subTest(original=original):
                added, _ = keys.edit(original, "add")
                self.assertEqual(keys.edit(added, "add")[0], added)
                self.assertEqual(keys.edit(added, "status")[1], "remove")
                self.assertEqual(keys.edit(added, "remove")[0], original)
                self.assertEqual(added.count(",XF86MonBrightnessUp,"), 1)
                self.assertEqual(added.count(",XF86MonBrightnessDown,"), 1)

    def test_keep_custom_bindings(self):
        custom = ("bind = none, XF86MonBrightnessDown, spawn, my-brightness-down\n"
                  "bindr=NONE,XF86MonBrightnessUp,spawn,my-brightness-up\n")
        for action in ("add", "remove", "status"):
            self.assertEqual(keys.edit(custom, action), (custom, "bound"))

    def test_seed_and_control_use_the_same_shortcuts(self):
        config = (ROOT / "arch/mango.conf").read_text()
        for key, delta in keys.BINDINGS.items():
            self.assertEqual(config.count(keys.binding(key, delta)), 1)

    def test_file_mode_and_symlink(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "mango.conf"
            link = Path(tmp) / "link.conf"
            path.write_text("# custom")
            path.chmod(0o640)
            link.symlink_to(path)
            with patch.dict(os.environ, KIROSHI_MANGO_CONFIG=str(link)), \
                    patch.object(keys.shutil, "which", return_value="/usr/bin/brightnessctl"):
                self.assertEqual(keys.manage("add")["mode"], "remove")
                self.assertFalse(keys.manage("add")["changed"])
                self.assertEqual(keys.manage("remove")["mode"], "add")
                self.assertEqual(path.stat().st_mode & 0o777, 0o640)
                self.assertTrue(link.is_symlink())
                self.assertEqual(path.read_text(), "# custom")


class Startup(unittest.TestCase):
    def test_logo_fits_splash(self):
        self.assertEqual([len(row) for row in boot.LOGO], [42] * 5)

    def test_disabled(self):
        self.assertFalse(boot.disabled({}))
        for settings in ({"asciiEnabled": False}, {"asciiBoot": False},
                         {"powerMode": "eco"}, {"powerMode": "ultra"}, {"powerMode": "maximum"}):
            self.assertTrue(boot.disabled(settings))

    def test_preview_does_not_consume_startup(self):
        with tempfile.TemporaryDirectory() as tmp, \
                patch.dict(os.environ, XDG_RUNTIME_DIR=tmp), \
                patch.object(boot, "marker", return_value=Path(tmp) / "console"), \
                patch.object(boot, "hardware", return_value={"logo": boot.LOGO}):
            for mode, visible in (("--preview", True), ("--session", True),
                                  ("--session", False), ("--preview", True)):
                with contextlib.redirect_stdout(io.StringIO()) as output:
                    boot.main(mode)
                self.assertEqual("logo" in json.loads(output.getvalue()), visible)

    def test_console_honours_switch_and_resets_tty(self):
        with tempfile.TemporaryDirectory() as tmp, \
                patch.dict(os.environ, XDG_CONFIG_HOME=tmp), \
                patch.object(boot, "marker", return_value=Path(tmp) / "console"), \
                patch.object(boot.signal, "signal"), patch.object(boot.time, "sleep"), \
                patch.object(boot.os, "get_terminal_size", return_value=(80, 25)):
            settings = Path(tmp) / "kiroshi-control.json"
            for enabled in (False, True):
                settings.write_text(json.dumps({"asciiEnabled": enabled, "asciiSymbols": "\033[99m"}))
                with contextlib.redirect_stdout(io.StringIO()) as output:
                    output.isatty = lambda: True
                    boot.console()
                self.assertEqual(boot.marker().exists(), enabled)
                if enabled:
                    self.assertTrue(output.getvalue().endswith("\033[?25h"))
                    self.assertNotIn("\033[99m", output.getvalue())
                else:
                    self.assertEqual(output.getvalue(), "")


class Backup(unittest.TestCase):
    def test_round_trip(self):
        with tempfile.TemporaryDirectory() as tmp, \
                patch.object(backup, "CONFIG", Path(tmp) / "prefs"), \
                patch.object(backup, "RULES", Path(tmp) / "rules"):
            data = dict.fromkeys(backup.ASCII_SWITCHES, False)
            data.update(asciiSymbols=".:#█", asciiSpeed=0.5, asciiDensity=1.25,
                        asciiColor="#abc123", weatherCity="Город", artTree=2, artCover=1,
                        widgetOrder=["cpu", "artTree", "artCover"])
            backup.write(backup.CONFIG, data)
            url = (Path(tmp) / "backup.json").as_uri()
            backup.main("save", url)
            backup.write(backup.CONFIG, {"asciiEnabled": True, "unrelated": "keep"})
            backup.main("restore", url, "widgets", "ascii")
            self.assertEqual(backup.read(backup.CONFIG), dict(data, unrelated="keep"))

    def test_invalid_preferences(self):
        for k, v in (("asciiDensity", True), ("asciiBoot", 1), ("asciiSpeed", 100),
                     ("asciiSymbols", "a b"), ("asciiColor", "<red>"), ("weatherCity", "bad\ncity")):
            with self.assertRaises(ValueError, msg=k):
                backup.validate({"ascii": {k: v}})

    def test_panel_settings_restore_independently_from_ascii(self):
        with tempfile.TemporaryDirectory() as tmp, \
                patch.object(backup, "CONFIG", Path(tmp) / "prefs"), \
                patch.object(backup, "RULES", Path(tmp) / "rules"):
            motion = dict(panelAnimations=False, panelStyle="unfold", panelSpeed=1.75,
                          asciiWallpaper=True, asciiWallpaperStyle="matrix", asciiWallpaperSize="fine")
            backup.write(backup.CONFIG, dict(motion, asciiPanels=False, artWeather=2))
            url = (Path(tmp) / "backup.json").as_uri()
            backup.main("save", url)
            backup.write(backup.CONFIG, dict(asciiPanels=True, artWeather=4, panelStyle="fade"))
            backup.main("restore", url, "appearance")
            self.assertEqual(backup.read(backup.CONFIG), dict(motion, asciiPanels=True, artWeather=4))

    def test_panel_settings_validation(self):
        for style in ("ascii", "slide", "side", "fade", "zoom", "unfold"):
            for speed in (0.5, 1, 2.25, 3):
                backup.validate({"appearance": dict(panelStyle=style, panelSpeed=speed, panelAnimations=True)})
        for key, value in (("asciiWallpaperStyle", "unsupported"), ("asciiWallpaperSize", 1),
                           ("panelAnimations", 1), ("panelStyle", "unknown"),
                           ("panelSpeed", True), ("panelSpeed", 0.25), ("panelSpeed", 3.01),
                           ("panelSpeed", "1"), ("panelSpeed", float("nan"))):
            with self.assertRaises(ValueError, msg=key):
                backup.validate({"appearance": {key: value}})


if __name__ == "__main__":
    unittest.main()
