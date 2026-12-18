"""Apply the two normal window borders from the selected Kiroshi palette."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

SETTING = re.compile(
    r"^([ \t]*)(focus_color|border_color)([ \t]*=[ \t]*)0x([0-9a-fA-F]{8})([ \t]*(?:#.*)?)$",
    re.MULTILINE,
)


def rgb(value):
    return tuple(bytes.fromhex(value.removeprefix("#")))


def chroma(value):
    channels = rgb(value)
    return max(channels) - min(channels)


def borders(theme, preset, template):
    colors = theme["colors"]
    focus = colors["color4"].lstrip("#")
    inactive = colors["color8"].lstrip("#")
    values = {"focus_color": focus + "ff", "border_color": inactive + "ff"}
    if preset.startswith("custom:"):
        values["focus_color"] = theme["ui"]["accent"][1:] + "ff"
        return values
    for match in SETTING.finditer(template):
        values[match[2]] = match[4].lower()

    # Only adjust Auto's standard pywal mappings when the accent is nearly gray.
    if preset == "Auto" and values["focus_color"][:6] == focus.lower() and chroma(focus) < 32:
        accent = max((colors[f"color{i}"] for i in range(1, 7)), key=chroma)
        if chroma(accent) >= 48:
            values["focus_color"] = accent[1:] + values["focus_color"][6:]
            if values["border_color"][:6] == inactive.lower():
                bg = rgb(theme["special"]["background"])
                muted = bytes(round(a * 0.55 + b * 0.45) for a, b in zip(rgb(accent), bg))
                values["border_color"] = muted.hex() + values["border_color"][6:]
    return values


def main():
    if not os.getenv("MANGO_INSTANCE_SIGNATURE") and "mango" not in os.getenv("XDG_CURRENT_DESKTOP", "").lower().split(":"):
        return
    theme = json.loads(Path(sys.argv[1]).read_text())
    cache = os.getenv("PYWAL_CACHE_DIR") or Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "wal"
    config = Path(cache) / "mango-colors.conf"
    template = config.read_text() if config.is_file() else ""
    values = borders(theme, sys.argv[2], template)
    updated = SETTING.sub(lambda m: f"{m[1]}{m[2]}{m[3]}0x{values[m[2]]}{m[5]}", template)
    if updated != template:
        with tempfile.NamedTemporaryFile(mode="w", dir=config.parent, delete=False) as f:
            tmp = Path(f.name)
            try:
                f.write(updated)
                f.flush()
                tmp.chmod(config.stat().st_mode & 0o777)
                tmp.replace(config)
            finally:
                tmp.unlink(missing_ok=True)
    for key, value in values.items():
        subprocess.run(["mmsg", "dispatch", f"setoption,{key},0x{value}"], stdout=sys.stderr, check=True)


if __name__ == "__main__":
    main()
