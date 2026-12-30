"""Opt-in zsh integration. No command strings are captured or persisted."""
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile

CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
RC = Path(os.getenv("ZDOTDIR") or Path.home()) / ".zshrc"
SCRIPTS = CONFIG / "quickshell/kiroshi/scripts"
DELAY = CONFIG / "kiroshi-terminal-seconds"
START = b"# >>> Revelation command notifications >>>"
END = b"# <<< Revelation command notifications <<<"
SOURCE = b'"${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/kiroshi/scripts/terminal.zsh"'
BLOCK = b"\n" + START + b"\n[[ ! -r " + SOURCE + b" ]] || source " + SOURCE + b"\n" + END + b"\n"
CHOICES = (5, 10, 30, 60, 120, 300)


def atomic(path, contents, original=None):
    if path.is_symlink():
        raise ValueError("link")
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        tmp = Path(output.name)
        try:
            output.write(contents)
            output.flush()
            if path.exists():
                if original is not None and path.read_bytes() != original:
                    raise ValueError("changed")
                os.fchmod(output.fileno(), stat.S_IMODE(path.stat().st_mode) & 0o777)
            elif original:
                raise ValueError("changed")
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def seconds():
    try:
        value = int(DELAY.read_text())
        return value if value in CHOICES else 0
    except (OSError, ValueError):
        return 0


def configure(action, delay=10):
    if RC.is_symlink() or DELAY.is_symlink():
        raise ValueError("link")
    old = RC.read_bytes() if RC.exists() else b""
    present = BLOCK in old
    if old.count(START) != int(present) or old.count(END) != int(present):
        raise ValueError("changed")
    installed = all((SCRIPTS / item).is_file() for item in ("terminal.zsh", "terminal-notify.py"))
    if action == "enable":
        if not installed or delay not in CHOICES:
            raise ValueError("missing")
        if not present:
            atomic(RC, old + BLOCK, old)
        atomic(DELAY, f"{delay}\n".encode())
        present = True
    elif action == "disable":
        if present:
            head, tail = old.split(BLOCK, 1)
            separator = b"\n" if head and tail and not head.endswith(b"\n") else b""
            atomic(RC, head + separator + tail, old)
        DELAY.unlink(missing_ok=True)
        present = False
    elif action != "status":
        raise ValueError("invalid")
    return {"active": present, "seconds": seconds(), "installed": installed, "file": str(RC)}


def notify(elapsed, result):
    threshold = seconds()
    if not threshold or elapsed < threshold or not 0 <= result <= 255:
        return
    try:
        prefs = json.loads((CONFIG / "kiroshi-control.json").read_text())
    except (OSError, ValueError):
        prefs = {}
    if isinstance(prefs, dict) and prefs.get("language") == "en":
        title = "Command completed" if not result else "Command failed"
        body = f"{elapsed} s · Exit code {result}"
    else:
        title = "Команда выполнена" if not result else "Ошибка команды"
        body = f"{elapsed} с · Код выхода {result}"
    subprocess.run(["notify-send", "-a", "Revelation Shell", "-i", "utilities-terminal", "--", title, body],
                   timeout=5, check=True)


if __name__ == "__main__":
    try:
        action = sys.argv[1]
        if action == "emit":
            notify(int(sys.argv[2]), int(sys.argv[3]))
        else:
            print(json.dumps(configure(action, int(sys.argv[2]) if len(sys.argv) > 2 else 10)))
    except ValueError as error:
        print(json.dumps({"error": str(error)}))
    except (IndexError, OSError, subprocess.SubprocessError):
        print(json.dumps({"error": "write"}))
