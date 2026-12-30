"""Coordinate laptop refresh and reversible backlight changes for power saving."""
import fcntl
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def run(*args):
    return subprocess.run(["wlr-randr", *args], check=True, timeout=5,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout


def rate(mode):
    value = mode.get("refresh")
    if type(value) not in (float, int) or not math.isfinite(value):
        return 0
    # wlr-randr reports Hz, some earlier clients printed millihertz.
    return round(value * 1000 if value < 1000 else value)


def panels(outputs):
    if not isinstance(outputs, list):
        return []
    choices = []
    for output in outputs:
        name = output.get("name", "")
        if not re.fullmatch(r"(?:eDP|LVDS|DSI)-[0-9]+(?:-[0-9]+)*", name) or not output.get("enabled"):
            continue
        modes = output.get("modes", [])
        current = next((m for m in modes if m.get("current")), None)
        if not current or not rate(current):
            continue
        w, h = current["width"], current["height"]
        if not all(type(n) is int and 1 <= n <= 32768 for n in (w,h)):
            continue
        rates = sorted({rate(m) for m in modes if m.get("width") == w and m.get("height") == h
                        and 10000 <= rate(m) <= 1000000})
        if rate(current) in rates:
            choices.append(dict(name=name, width=w, height=h, current=rate(current), rates=rates))
    return choices


def outputs():
    return panels(json.loads(run("--json")))


def matching(plan):
    return next((p for p in outputs() if all(p[k] == plan.get(k) for k in ("name","width","height"))), None)


def switch(panel, hz):
    if hz not in panel["rates"]:
        return "unsupported"
    if panel["current"] == hz:
        return "ok"
    mode = f'{panel["width"]}x{panel["height"]}@{hz/1000:.3f}Hz'
    args = ["--output",panel["name"],"--mode",mode]
    run("--dryrun",*args)
    run(*args)
    return "ok"


def remember(state, data):
    file = tempfile.NamedTemporaryFile(mode="w", dir=state.parent, delete=False)
    temp = Path(file.name)
    try:
        with file:
            json.dump(data, file)
        os.replace(temp, state)
    finally:
        temp.unlink(missing_ok=True)


def same_panel(panel, owner):
    return isinstance(owner, dict) and all(panel[k] == owner.get(k) for k in ("name", "width", "height"))


def apply(plan, source, state):
    try:
        owner = json.loads(state.read_text())
    except (FileNotFoundError, ValueError):
        owner = None
    maximum = source == "maximum"
    if maximum:
        available = outputs()
        if not available:
            return "ok"
        panel = next((p for p in available if same_panel(p, plan)), available[0])
        # A shell reload or connecting another monitor must not undo a manual change.
        if same_panel(panel, owner) and owner.get("maximum"):
            return "ok"
        selected = min(panel["current"], min(panel["rates"], key=lambda hz: abs(hz - 60000)))
    elif not plan:
        if isinstance(owner,dict):
            old = matching(owner)
            # Do not undo a subsequent manual resolution or refresh change.
            if old and old["current"] == owner.get("last"):
                result = switch(old, owner.get("initial"))
                if result != "ok":
                    return result
            state.unlink(missing_ok=True)
        return "ok"
    else:
        if source not in ("ac","battery"):
            return "waiting"
        panel = matching(plan)
        if not panel or any(type(plan.get(k)) is not int or plan[k] not in panel["rates"] for k in ("battery","ac")):
            # A stale AC/battery plan must not strand the built-in panel at 60 Hz.
            if isinstance(owner, dict) and owner.get("maximum"):
                apply(None, "", state)
            return "unsupported"
        selected = plan[source]
        if same_panel(panel, owner) and owner.get("maximum"):
            if panel["current"] != owner.get("last"):
                state.unlink(missing_ok=True)
                return "ok"
        elif panel["current"] == selected:
            return "ok"
    initial = panel["current"]
    if (same_panel(panel, owner)
            and owner.get("last") == initial and owner.get("initial") in panel["rates"]):
        initial = owner["initial"]
    snapshot = {k:panel[k] for k in ("name","width","height")}
    snapshot.update(initial=initial, last=selected, maximum=maximum)
    # Preserve the previous AC/battery owner if the compositor rejects the mode.
    remember(state, snapshot)
    try:
        result = switch(panel, selected)
    except (OSError, subprocess.SubprocessError):
        if owner is None:
            state.unlink(missing_ok=True)
        else:
            remember(state, owner)
        raise
    if not maximum and selected == initial:
        state.unlink(missing_ok=True)
    return result


def brightness(*args):
    return subprocess.run(["brightnessctl", *args], timeout=4, check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, text=True).stdout


def lights():
    devices = {}
    for row in brightness("-m", "-l").splitlines():
        fields = row.split(",")
        if len(fields) != 5:
            continue
        name, kind, level, _, limit = fields
        if not re.fullmatch(r"[a-zA-Z0-9_.:-]+", name) or kind in devices:
            continue
        if kind == "backlight" and name.lower().startswith("ddcci"):
            continue
        if kind != "backlight" and not (kind == "leds" and name.endswith(":kbd_backlight")):
            continue
        if level.isdecimal() and limit.isdecimal() and 0 <= int(level) <= int(limit) and int(limit):
            devices[kind] = (name, int(level), int(limit))
    return devices


def backlights(maximum, state):
    if maximum == state.exists():
        return "ok"
    devices = lights()
    if maximum:
        changes = {}
        for kind, (name, level, limit) in devices.items():
            target = max(1, limit * 30 // 100) if kind == "backlight" else 0
            if level > target:
                changes[kind] = [name, level, target, limit]
        # Even a dim screen must be left alone if the user brightens it later.
        remember(state, changes)
    else:
        changes = json.loads(state.read_text())
    failed = {}
    for kind, (name, current, limit) in devices.items():
        entry = changes.get(kind)
        if not isinstance(entry, list) or len(entry) != 4:
            continue
        device, old, target, size = entry
        if (name != device or limit != size or type(old) is not int or type(target) is not int
                or not 0 <= target < old <= limit or current != (old if maximum else target)):
            continue
        try:
            brightness("-q", "-c", kind, "-d", name, "set", str(target if maximum else old))
        except (OSError, subprocess.SubprocessError):
            failed[kind] = entry
    if maximum and failed:
        # Do not claim a rejected change. If a command timed out after the
        # write, retain the original level only when we can see that target.
        actual = lights()
        for kind, (name, _, target, limit) in failed.items():
            if actual.get(kind) != (name, target, limit):
                changes.pop(kind)
        remember(state, changes)
    elif not maximum:
        if failed:
            remember(state, failed)
        else:
            state.unlink(missing_ok=True)
    return "lights" if failed else "ok"


def main(args):
    if args == ["probe"]:
        return {"panels":outputs()}
    if len(args) != 3 or args[0] != "apply" or not os.environ.get("XDG_RUNTIME_DIR"):
        return {"error":"invalid"}
    folder = Path(os.environ["XDG_RUNTIME_DIR"])
    plan, source = json.loads(args[1]), args[2]
    with (folder / "revelation-display.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        # One missing utility must not prevent the other setting from being restored.
        try:
            light = backlights(source == "maximum", folder / "revelation-maximum.json")
        except (OSError, subprocess.SubprocessError, ValueError, AttributeError):
            light = "lights"
        try:
            status = apply(plan, source, folder / "revelation-display-rate.json")
        except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, AttributeError):
            status = "failed"
        return {"status":light if status == "ok" else status}


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:])))
    except FileNotFoundError:
        print('{"error":"missing"}')
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, AttributeError):
        print('{"error":"failed"}')
