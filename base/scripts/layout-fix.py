"""Convert a PRIMARY selection on demand. Never put its contents in argv or logs."""
import json
import shutil
import subprocess
import sys
import time

EN = r"""`qwertyuiop[]asdfghjkl;'zxcvbnm,./~QWERTYUIOP{}ASDFGHJKL:"ZXCVBNM<>?@#$^&|"""
RU = "ёйцукенгшщзхъфывапролджэячсмитьбю.ЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,\"№;:?/"


TO_RU = str.maketrans(EN, RU)
TO_EN = str.maketrans(RU, EN)


def convert(text):
    latin = sum(c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" for c in text)
    cyrillic = sum("а" <= c <= "я" or "А" <= c <= "Я" or c in "Ёё" for c in text)
    if not latin and not cyrillic:
        return text
    if latin and cyrillic:
        # For mixed text preserve ambiguous punctuation, flip only the letters.
        return "".join(c.translate(TO_RU) if c.isascii() and c.isalpha()
                       else c.translate(TO_EN) if c in RU and c.isalpha()
                       else c for c in text)
    return text.translate(TO_EN if cyrillic else TO_RU)


def run(cmd, data=None):
    # A background wl-copy owner may outlive its parent. Only commands that
    # supply data to this helper need a stdout pipe.
    return subprocess.run(cmd, input=data, check=True, timeout=2,
                          stdout=subprocess.PIPE if data is None else subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL).stdout


def focus():
    obj = json.loads(run(["mmsg", "get", "focusing-client"]))
    if not isinstance(obj, dict):
        return None
    client = obj.get("client", obj)
    if not isinstance(client, dict) or not isinstance(client.get("id"), int):
        return None
    return client["id"], str(client.get("appid") or client.get("app_id") or "")


def correct():
    first = focus()
    if not first:
        return "focus"
    try:
        raw = run(["wl-paste", "--primary", "--no-newline", "--type", "text"])
    except subprocess.CalledProcessError:
        return "empty"
    if not raw or len(raw) > 65536 or b"\0" in raw:
        return "empty"
    text = raw.decode("utf-8")
    result = convert(text)
    if text == result:
        return "unchanged"
    # Terminal selections generally aren't editable. Do not synthesize Return,
    # tabs or control characters, even if the selected text contains them.
    app = first[1].lower().split(".")[-1]
    terminal = app in {"kitty", "alacritty", "wezterm", "foot", "footclient", "konsole",
                       "terminal", "ghostty", "xterm", "tilix", "contour", "ptyxis",
                       "kgx", "console", "rio", "urxvt", "xfce4-terminal", "terminator"}
    direct = (bool(app) and not terminal and result.isprintable() and len(result) <= 512
              and shutil.which("wtype"))
    time.sleep(0.08)
    if first != focus():
        return "focus"
    if direct:
        try:
            run(["wtype", "-"], result.encode())
            return "ok"
        except subprocess.CalledProcessError:
            pass
    run(["wl-copy", "--sensitive", "--type", "text/plain;charset=utf-8"], result.encode())
    return "copied"


if __name__ == "__main__":
    try:
        print(correct())
    except (OSError, ValueError, subprocess.SubprocessError):
        print("failed")
