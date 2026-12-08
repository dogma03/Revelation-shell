"""Read and restore the user-facing Kiroshi settings, one section at a time."""
import json
import os
from pathlib import Path
import sys
import tempfile
from urllib.parse import urlsplit, unquote

CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "kiroshi-control.json"
RULES = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state") / "kiroshi/notification-rules.json"
GROUPS = {
    "widgets": "cpu packets ram radar heat disk tags moon music events".split(),
    "appearance": ["accent", "opacity"],
    "power": ["powerMode"],
}
SECTIONS = {*GROUPS, "notifications"}


def read(path, optional=False):
    try:
        with path.open(encoding="utf-8") as file:
            raw = file.read(2_000_001)
    except FileNotFoundError:
        if optional:
            return {}
        raise
    if len(raw) > 2_000_000:
        raise ValueError("Файл слишком большой")
    data = json.loads(raw)
    if not isinstance(data, dict):
        raise ValueError("Ожидался объект JSON")
    return data


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as file:
        tmp = Path(file.name)
        try:
            json.dump(data, file, ensure_ascii=False, indent=2, allow_nan=False)
            file.flush()
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def validate(sections):
    if not isinstance(sections, dict) or not sections or sections.keys() - SECTIONS:
        raise ValueError("Неизвестные разделы копии")
    for group, entries in sections.items():
        if not isinstance(entries, dict):
            raise ValueError("Повреждён раздел " + group)
        for key, value in entries.items():
            if group == "notifications":
                ok = key.startswith(("name:", "desktop:", "tray:")) and value in ("silent", "history", "sound")
            elif key not in GROUPS[group]:
                ok = False
            elif group == "widgets":
                ok = type(value) is int and 0 <= value <= 4
            elif key == "opacity":
                ok = type(value) in (int, float) and value in (0.6, 0.8, 1)
            elif key == "accent":
                import re
                ok = isinstance(value, str) and (value == "" or re.fullmatch(r"#[0-9a-fA-F]{6}", value))
            else:
                ok = value in ("ultra", "eco", "balanced", "performance")
            if not ok:
                raise ValueError("Недопустимое значение в разделе " + group)


def main(action, url, *selected):
    location = urlsplit(url)
    if location.scheme != "file" or location.netloc not in ("", "localhost"):
        raise ValueError("Выберите локальный файл")
    path = Path(unquote(location.path))
    if path.resolve() in (CONFIG.resolve(), RULES.resolve()):
        raise ValueError("Выберите отдельный файл для резервной копии")
    if action == "save":
        prefs = read(CONFIG, optional=True)
        sections = {group: {k: prefs[k] for k in keys if k in prefs} for group, keys in GROUPS.items()}
        sections["notifications"] = read(RULES, optional=True)
        validate(sections)
        write(path, {"format": "kiroshi-settings", "version": 1, "sections": sections})
        return
    data = read(path)
    if data.get("format") != "kiroshi-settings" or data.get("version") != 1:
        raise ValueError("Неизвестный формат копии Kiroshi")
    sections = data.get("sections")
    validate(sections)
    if action == "inspect":
        print(json.dumps({key: len(entries) for key, entries in sections.items()}))
        return
    if action != "restore" or not selected or set(selected) - sections.keys():
        raise ValueError("Выберите разделы для восстановления")
    if any(group in GROUPS for group in selected):
        prefs = read(CONFIG, optional=True)
        for group in selected:
            if group in GROUPS:
                for key in GROUPS[group]:
                    prefs.pop(key, None)
                prefs.update(sections[group])
        write(CONFIG, prefs)
    if "notifications" in selected:
        write(RULES, sections["notifications"])


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError) as error:
        sys.exit(str(error))
