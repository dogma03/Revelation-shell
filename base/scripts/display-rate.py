"""Read and switch only advertised refresh rates of an active laptop panel."""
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


def apply(plan, source, state):
    try:
        owner = json.loads(state.read_text())
    except (FileNotFoundError, ValueError):
        owner = None
    if not plan:
        if isinstance(owner,dict):
            old = matching(owner)
            # Do not undo a subsequent manual resolution or refresh change.
            if old and old["current"] == owner.get("last"):
                result = switch(old, owner.get("initial"))
                if result != "ok":
                    return result
            state.unlink(missing_ok=True)
        return "ok"
    if source not in ("ac","battery"):
        return "waiting"
    panel = matching(plan)
    if not panel or any(type(plan.get(k)) is not int or plan[k] not in panel["rates"] for k in ("battery","ac")):
        return "unsupported"
    selected = plan[source]
    if panel["current"] == selected:
        return "ok"
    initial = panel["current"]
    if (isinstance(owner,dict) and all(panel[k] == owner.get(k) for k in ("name","width","height"))
            and owner.get("last") == initial and owner.get("initial") in panel["rates"]):
        initial = owner["initial"]
    remember = {k:panel[k] for k in ("name","width","height")}
    remember.update(initial=initial, last=selected)
    with tempfile.NamedTemporaryFile(mode="w", dir=state.parent, delete=False) as f:
        temp = Path(f.name)
        json.dump(remember,f)
    try:
        result = switch(panel, selected)
        if result == "ok":
            os.replace(temp,state)
        return result
    finally:
        temp.unlink(missing_ok=True)


def main(args):
    if args == ["probe"]:
        return {"panels":outputs()}
    if len(args) != 3 or args[0] != "apply" or not os.environ.get("XDG_RUNTIME_DIR"):
        return {"error":"invalid"}
    path = Path(os.environ["XDG_RUNTIME_DIR"])/"revelation-display-rate.json"
    return {"status":apply(json.loads(args[1]),args[2],path)}


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:])))
    except FileNotFoundError:
        print('{"error":"missing"}')
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, AttributeError):
        print('{"error":"failed"}')
