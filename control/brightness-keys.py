"""Manage only Kiroshi's own optional XF86 brightness bindings."""
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import tempfile

BINDINGS = {"XF86MonBrightnessUp": "+5%", "XF86MonBrightnessDown": "5%-"}


def config_path():
    root = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
    override = os.getenv("KIROSHI_MANGO_CONFIG")
    if override:
        return Path(override).expanduser()
    session = root / "kiroshi-mango/config.conf"
    return session if session.is_file() else root / "mango/config.conf"


def binding(key, delta):
    return (f"# Kiroshi brightness {key}\n"
            f"bind=NONE,{key},spawn,brightnessctl -q -c backlight set {delta}\n")


def edit(text, action):
    newline = "\r\n" if "\r\n" in text else "\n"
    blocks = [binding(k, v).replace("\n", newline) for k, v in BINDINGS.items()]
    own = [block for block in blocks if re.search("^" + re.escape(block), text, re.M)]
    missing = [binding(k, v) for k, v in BINDINGS.items() if not re.search(
        rf"^\s*bind\w*\s*=\s*none\s*,\s*{k}\s*,", text, re.I | re.M)]
    if action == "add" and missing:
        addition = "".join(missing).replace("\n", newline)
        # Preserve the final line exactly, including the absence of a newline.
        text = text + addition if text.endswith("\n") else addition + text
    elif action == "remove":
        for part in own:
            text = re.sub("^" + re.escape(part), "", text, flags=re.M)
    return text, "remove" if own else "add" if missing else "bound"


def manage(action):
    path = config_path().resolve()
    if not path.is_file():
        return {"mode": "missing"}
    source = path.read_bytes().decode("utf-8")
    updated, mode = edit(source, action)
    if (mode == "add" or action == "add") and not shutil.which("brightnessctl"):
        return {"mode": "tool"}
    if source != updated:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as out:
            tmp = Path(out.name)
            try:
                os.fchmod(out.fileno(), stat.S_IMODE(path.stat().st_mode))
                out.write(updated)
                out.flush()
                os.fsync(out.fileno())
                if source != path.read_bytes().decode("utf-8"):
                    raise OSError("configuration changed")
                os.replace(tmp, path)
            finally:
                tmp.unlink(missing_ok=True)
        mode = edit(updated, "status")[1]
    return {"mode": mode, "changed": source != updated, "path": str(path)}


if __name__ == "__main__":
    try:
        print(json.dumps(manage(sys.argv[1] if len(sys.argv) > 1 else "status")))
    except (OSError, UnicodeError):
        print(json.dumps({"mode": "error"}))
