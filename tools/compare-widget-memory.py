"""Compare the running desktop with a fresh Revelation session using an alternative widget layout."""
import argparse
import json
import os
import signal
import subprocess
import tempfile
import time
from pathlib import Path


def shell_pss():
    instances = json.loads(subprocess.check_output(["qs", "list", "-c", "kiroshi", "--json"]))
    if len(instances) != 1:
        raise RuntimeError("Ожидался один запущенный профиль Revelation")
    pid = instances[0]["pid"]
    lines = Path(f"/proc/{pid}/smaps_rollup").read_text().splitlines()
    return pid, next(int(s.split()[1]) / 1024 for s in lines if s.startswith("Pss:"))


def replace(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    os.replace(tmp.name, path)


def interrupt(signum, frame):
    raise KeyboardInterrupt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--one-corner", action="store_true",
                        help="Group the same enabled cards in one window per display")
    args = parser.parse_args()
    label = "один угол" if args.one_corner else "без виджетов"
    path = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "kiroshi-control.json"
    original = path.read_bytes() if path.exists() else None
    prefs = json.loads(original) if original is not None else {}
    for key in "cpu packets ram radar heat disk tags moon music events".split():
        # All built-in cards default to a visible corner unless explicitly temporary_layout.
        prefs[key] = 1 if args.one_corner and prefs.get(key, 1) != 0 else 0
    temporary_layout = json.dumps(prefs).encode()
    shell_pss()  # Confirm the profile and its memory counters are accessible first.
    print("Замер с текущей раскладкой, 30 секунд…", flush=True)
    subprocess.run(["kiroshi-mode", "on"], check=True)
    time.sleep(30)
    before_pid, before = shell_pss()
    if (path.read_bytes() if path.exists() else None) != original:
        raise RuntimeError("Настройки изменились во время замера. Запусти сравнение ещё раз.")
    # Leave a recovery copy in case the session loses power during measurement.
    if original is not None:
        with tempfile.NamedTemporaryFile(prefix="kiroshi-before-widget-check-", suffix=".json",
                                         dir=path.parent, delete=False) as backup:
            backup.write(original)
            backup_path = Path(backup.name)
        print(f"Копия настроек: {backup_path}", flush=True)
    signal.signal(signal.SIGTERM, interrupt)
    signal.signal(signal.SIGHUP, interrupt)
    print(f"Замер ({label}), 30 секунд…", flush=True)
    try:
        replace(path, temporary_layout)
        subprocess.run(["kiroshi-mode", "on"], check=True)
        time.sleep(30)
        pid, after = shell_pss()
        if pid == before_pid:
            raise RuntimeError("PID не изменился, замер несопоставим")
        print(f"До: {before:.1f} МиБ; {label}: {after:.1f} МиБ; разница: {before-after:+.1f} МиБ PSS")
    finally:
        if path.exists() and path.read_bytes() == temporary_layout:
            if original is None:
                path.unlink()
            else:
                replace(path, original)
                backup_path.unlink()
            subprocess.run(["kiroshi-mode", "on"], check=True)
        else:
            print("Во время замера настройки изменились. Текущую версию сохранили.")


if __name__ == "__main__":
    main()
