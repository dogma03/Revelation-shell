"""Add missing global multimedia key bindings to the user's Mango config."""
import re
import sys
from pathlib import Path
from fcntl import flock, LOCK_EX

config = Path(sys.argv[1])
binary = Path(sys.argv[2]).resolve()
keys = {"XF86AudioRaiseVolume": "up", "XF86AudioLowerVolume": "down", "XF86AudioMute": "mute"}
with config.open("r+", encoding="utf-8") as stream:
    flock(stream, LOCK_EX)
    source = stream.read()
    missing = []
    for key, action in keys.items():
        if re.search(rf"^\s*bind\s*=\s*none\s*,\s*{key}\s*,", source, re.I | re.M):
            continue
        missing.append(f"bind=NONE,{key},spawn,{binary} {action}")
    if missing:
        stream.write("\n# Revelation: keyboard volume knob\n" + "\n".join(missing) + "\n")
