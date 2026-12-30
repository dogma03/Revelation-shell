"""Exercise the chooser and its real wallpaper scripts without a compositor."""
import json
from pathlib import Path
import runpy
import shutil
import tempfile
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
BENCH = runpy.run_path(str(ROOT / "tools/benchmark-shell.py"))


@unittest.skipUnless(shutil.which("qs") and shutil.which("magick"), "Quickshell and ImageMagick required")
class WallpaperSelection(unittest.TestCase):
    def test_reopen_filter_and_ascii_during_selection(self):
        with tempfile.TemporaryDirectory() as folder:
            home = Path(folder)
            env, entry = BENCH["stage"](home, count=0)
            scripts = entry.parent / "scripts"
            scripts.mkdir()
            for name in ("wallpaper-set.sh", "wallpaper-restore.sh", "wallpaper-ascii.py"):
                shutil.copy2(ROOT / "base/scripts" / name, scripts)
            for name in ("wallpaper-render.sh", "apply-palette.sh"):
                shutil.copy2(ROOT / "quickshell" / name, scripts)
            (scripts / "mango-borders.py").write_text("")
            for name in ("bash", "base64", "cat", "dirname", "flock", "magick", "mkdir", "mktemp",
                         "mv", "python3", "readlink", "rm", "stat"):
                tool = home / "bin" / name
                tool.unlink(missing_ok=True)
                tool.symlink_to(shutil.which(name))
            state = home / "state/kiroshi"
            state.mkdir(parents=True)
            gallery = home / ".dotfiles/Wallpapers"
            gallery.mkdir(parents=True)
            (home / "Wallpapers").symlink_to(gallery)
            first = gallery / "Ночь #1.png"
            last = gallery / "день 2.png"
            external = home / first.name
            for path, color in ((first, "blue"), (last, "orange"), (external, "green")):
                Image.new("RGB", (240, 120), color).save(path)
            (state / "wallpaper").write_text(str(first) + "\n")
            (state / "wallpaper-filter").write_text("none 36 0 plain\n")
            # Delay listing until refresh. Keep the saved tile out of the first viewport.
            files = [str(gallery / f"{i}.png") for i in range(40)] + [str(first), str(last)]
            (home / "gallery.json").write_text(json.dumps({
                "files": files, "previews": dict.fromkeys(files, str(first))
            }, ensure_ascii=False) + "\n")
            env.update(FIRST=str(first), LAST=str(last), EXTERNAL=str(external))
            BENCH["stub"](entry.parent / "kiroshi-wallpaper-list",
                          'while read -r request; do cat "$HOME/gallery.json"; done')
            # Hold just the ASCII redraw. Another selection can queue while it runs.
            BENCH["stub"](entry.parent / "kiroshi-palette", r'''
if [ "$#" -gt 1 ]; then
    printf '%s\t%s\n' "$1" "$2" >> "$HOME/sources"
    while [ -d "$HOME" ] && [ -s "$HOME/hold" ]; do /bin/sleep 0.02; done
fi
echo '{}'
''')
            # Palette-only commands must never interpret helper output as a new image.
            BENCH["stub"](home / "bin/wal", 'echo "$XDG_STATE_HOME/kiroshi/filtered-0.png"')
            shutil.copyfile(ROOT / "tests/check-wallpaper-selection.qml", entry)
            log = BENCH["run_scene"](env, entry, timeout=18)
            self.assertIn("Wallpaper selection passed", log)
            self.assertEqual((home / "sources").read_text().splitlines(), [
                f"{first}\tAuto", f"{first}\tAuto", f"{first}\tAuto",
                f"{last}\tSoft", f"{last}\tVibrant", f"{last}\tVibrant"
            ])
            self.assertEqual((state / "wallpaper-filter").read_text().split()[:2], ["sepia", "67"])
            self.assertEqual((state / "wallpaper-frame").read_text().split()[0], "plain")
            self.assertEqual((state / "wallpaper").read_text().strip(), str(external))
