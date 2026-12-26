#!/usr/bin/env python3
"""On-demand Revelation scanner. A single selected frame lives in a Linux memfd."""
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
from contextlib import closing


REGION = re.compile(r"(-?\d+),(-?\d+) ([1-9]\d*)x([1-9]\d*)")


class ToolError(Exception):
    pass


def emit(**event):
    print(json.dumps(event), flush=True)


def run(args, *, data=None, output=subprocess.PIPE, timeout=10, no_match=()):
    # Neither OCR text nor QR data belongs in the process list, journal or log.
    try:
        with subprocess.Popen(args, stdin=subprocess.PIPE if data is not None else subprocess.DEVNULL,
                              stdout=output, stderr=subprocess.DEVNULL) as job:
            try:
                result, _ = job.communicate(data, timeout=timeout)
            except BaseException:
                job.kill()
                job.wait()
                raise
            if job.returncode in no_match:
                return b""
            if job.returncode:
                raise ToolError(args[0])
            return result
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ToolError(args[0]) from error


def region(value):
    match = REGION.fullmatch(value)
    if not match:
        raise ToolError("slurp")
    x, y, width, height = map(int, match.groups())
    if width * height > 50_000_000:
        raise ToolError("size")
    return x, y, width, height


def select(point, accent):
    args = ["slurp", "-p" if point else "-d", "-b", "#00000044", "-c", accent + "ff"]
    result = run(args, timeout=120, no_match=(1,)).decode("ascii").strip()
    if not result:
        return None
    return region(result)


def cursor(default):
    try:
        state = json.loads(run(["mmsg", "get", "cursorpos"], timeout=1))
        output = state.get("monitor") or default
        if isinstance(output, dict):
            output = output.get("name", default)
        return output, round(float(state["x"])), round(float(state["y"]))
    except (ToolError, KeyError, ValueError, TypeError, AttributeError):
        return default, None, None


def copy(text):
    if not text or not text.strip():
        raise ToolError("empty")
    run(["wl-copy", "--type", "text/plain;charset=utf-8"], data=text,
        output=subprocess.DEVNULL, timeout=4)


def pixel(path, u, v):
    from PIL import Image
    if not (0 <= u <= 1 and 0 <= v <= 1):
        raise ToolError("pixel")
    with Image.open(path) as image:
        rgb = image.convert("RGB").getpixel((min(image.width-1, int(u*image.width)),
                                              min(image.height-1, int(v*image.height))))
    return "#" + bytes(rgb).hex().upper()


def operate(path, command):
    if command == "text":
        languages = set(run(["tesseract", "--list-langs"]).decode().splitlines())
        selected = "+".join(k for k in ("rus", "eng") if k in languages)
        if not selected:
            raise ToolError("language")
        data = run(["tesseract", str(path), "stdout", "-l", selected, "--psm", "6"], timeout=25)
        copy(data.rstrip(b"\n\f"))
        return "text"
    if command == "qr":
        data = run(["zbarimg", "--quiet", "--nodbus", "--raw", "-Sdisable",
                    "-Sqrcode.enable", str(path)], no_match=(4,))
        copy(data.rstrip(b"\n"))
        return "qr"
    if command.startswith("color "):
        _, u, v = command.split()
        value = pixel(path, float(u), float(v))
        copy(value.encode("ascii"))
        return value
    raise ToolError("invalid")


def capture(mode, accent, default, fd):
    if not re.fullmatch("#[a-fA-F0-9]{6}", accent):
        accent = "#4fa3ae"
    state = {}
    if mode == "lens":
        output, x, y = cursor(default)
        if not output:
            raise ToolError("screen")
        args = ["-o", output]
        state.update(output=output, cursorX=x, cursorY=y)
    else:
        bounds = select(mode == "color", accent)
        if not bounds:
            return
        x, y, width, height = bounds
        state.update(x=x, y=y, w=width, h=height)
        args = ["-g", f"{x},{y} {width}x{height}"]
    path = Path(f"/proc/{os.getpid()}/fd/{fd}")
    run(["grim", *args, "-l", "1", "-"], output=fd)
    if os.fstat(fd).st_size == 0:
        raise ToolError("grim")
    if mode == "color":
        emit(result=operate(path, "color 0.5 0.5"))
        return
    emit(image=path.as_uri(), **state)
    # The window owns stdin. Closing its pipe releases the frame on reload,
    # cancellation and session exit, even if there was no close button event.
    for line in sys.stdin:
        command = line.strip()
        if command == "close":
            return
        if mode != "scan":
            continue
        try:
            emit(result=operate(path, command))
        except ToolError as error:
            emit(error=str(error))
        except (OSError, ValueError, ImportError):
            emit(error="pixel")


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in ("scan", "color", "lens"):
        raise SystemExit(2)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    try:
        fd = os.memfd_create("kiroshi-frame", os.MFD_CLOEXEC)
        with closing(os.fdopen(fd, "wb")):
            capture(*sys.argv[1:], fd)
    except ToolError as error:
        emit(error=str(error))
    except (ImportError, ValueError, OSError):
        emit(error="capture")


if __name__ == "__main__":
    main()
