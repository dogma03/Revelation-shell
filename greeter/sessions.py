"""Read system Wayland sessions; pass argv directly to greetd."""
import configparser
import json
from pathlib import Path
import shlex
import shutil

sessions = []
for path in Path("/usr/share/wayland-sessions").glob("*.desktop"):
    config = configparser.ConfigParser(interpolation=None)
    try:
        with path.open() as stream:
            config.read_file(stream)
        entry = config["Desktop Entry"]
        if entry.getboolean("Hidden", False) or entry.get("Type") != "Application":
            continue
        argv = shlex.split(entry["Exec"])
        if not argv or not shutil.which(entry.get("TryExec", argv[0])) or not shutil.which(argv[0]):
            continue
        # Only offer commands we can launch without desktop field-code expansion.
        if any("%" in arg for arg in argv):
            continue
        desktop = entry.get("DesktopNames", path.stem).strip(";").replace(";", ":")
        sessions.append(dict(id=path.stem, name=entry["Name"], desktop=desktop, argv=argv))
    except (OSError, KeyError, ValueError, configparser.Error):
        continue
print(json.dumps(sorted(sessions, key=lambda s: (s["id"] != "kiroshi", s["id"] != "mango", s["name"]))))
