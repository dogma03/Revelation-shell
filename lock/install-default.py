"""Switch existing locker hooks, preserving custom commands and previous config files."""
import argparse
import os
import re
import shlex
import shutil
import stat
import tempfile
from pathlib import Path


def replace_line(text, pattern, replacement):
    return re.sub(pattern, lambda match: match[1] + replacement + match[2], text, flags=re.M)


def configure(path, kind, locker):
    source = path.read_text()
    if kind == "mango":
        # swayidle takes shell commands as arguments: quote the inner command again.
        command = shlex.quote(locker)
        def update_idle(match):
            line = re.sub(r"""(?<= )(['"])hyprlock\1(?=\s|$)""", lambda _: command, match[0])
            target = re.escape(command)
            return re.sub(r"""(\btimeout[ \t]+)\d+(?=[ \t]+(['"]?)""" + target + r"""\2(?:\s|$))""",
                          r"\g<1>600", line)

        result = re.sub(r"(?m)^([ \t]*exec_once[ \t]*=[ \t]*swayidle\b[^\n]*)$", update_idle, source)
    elif kind == "hypridle":
        result = replace_line(source, r"^(\s*lock_cmd\s*=\s*)pidof hyprlock \|\| hyprlock([ \t]*(?:#.*)?)$", locker)
        if result != source and "loginctl lock-session" in result:
            if re.search(r"(?m)^\s*inhibit_sleep\s*=", result):
                result = re.sub(r"(?m)^([ \t]*inhibit_sleep\s*=\s*)[0-3]\b", r"\g<1>3", result)
            else:
                result = result.replace("lock_cmd = " + locker, "inhibit_sleep = 3\n    lock_cmd = " + locker, 1)
    else:
        result = replace_line(source, r"^([ \t]*lock\) exec )hyprlock([ \t]+;;[ \t]*)$", locker)
    if source == result and locker not in source:
        raise ValueError(f"{path}: неизвестная команда блокировки, файл оставлен без изменений")
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("locker", type=Path)
    parser.add_argument("mango", type=Path)
    args = parser.parse_args()
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    files = [(args.mango, "mango"), (config / "hypr/hypridle.conf", "hypridle"),
             (Path.home() / ".local/bin/noctalia", "shim")]
    locker = shlex.quote(str(args.locker.resolve()))
    updates = []
    for path, kind in files:
        if not path.exists() and kind != "mango":
            continue
        if kind == "shim" and "kiroshi" not in path.read_text():
            continue
        path = path.resolve(strict=True)
        updated = configure(path, kind, locker)
        if updated != path.read_text():
            updates.append((path, updated))
    for path, updated in updates:
        backup = path.with_name(path.name + ".before-kiroshi-lock")
        if not backup.exists():
            shutil.copy2(path, backup)
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as temp:
            try:
                temp.write(updated)
                temp.flush()
                os.fchmod(temp.fileno(), stat.S_IMODE(path.stat().st_mode))
                os.replace(temp.name, path)
            finally:
                Path(temp.name).unlink(missing_ok=True)
        print(f"{path} (копия: {backup})")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        raise SystemExit(str(error))
