"""Install session-specific files into XDG directories, preserving existing settings."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

assets = Path(__file__).resolve().parent
home = Path.home()
config = Path(os.getenv("XDG_CONFIG_HOME") or home / ".config")
cache = Path(os.getenv("PYWAL_CACHE_DIR") or Path(os.getenv("XDG_CACHE_HOME") or home / ".cache") / "wal")


def seed(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with path.open("x") as out:
            out.write(text)
    except FileExistsError:
        pass


template = (assets / "mango-colors.conf").read_text()
seed(config / "wal/templates/mango-colors.conf", template)
# The included file must exist even before the first call to wal.
seed(cache / "mango-colors.conf", "border_color=0x314256ff\nfocus_color=0x72bcc5ff\n")
seed(config / "kitty/kitty.conf", f"include {cache}/colors-kitty.conf\n")
mango = (assets / "mango.conf").read_text()
mango = mango.replace("@PROFILE@", str(config / "quickshell/kiroshi")).replace("@WAL@", str(cache))
seed(config / "kiroshi-mango/config.conf", mango)
seed(config / "kiroshi-control.json", json.dumps({"cpu": 1, "tags": 0, "powerMode": "performance"}) + "\n")
wallpapers = home / "Wallpapers"
wallpapers.mkdir(exist_ok=True)
if not any(p.is_file() and p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}
           for pattern in ("*", "*/*") for p in wallpapers.glob(pattern)):
    with tempfile.TemporaryDirectory(dir=wallpapers) as work:
        image = Path(work) / "kiroshi.png"
        subprocess.run(["magick", "-size", "1600x1000", "gradient:#0c1025-#326777", str(image)], check=True)
        image.replace(wallpapers / "kiroshi.png")
