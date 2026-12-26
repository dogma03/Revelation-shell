#!/usr/bin/env python3
"""On-demand Revelation scanner. A single selected frame lives in a Linux memfd."""
from datetime import datetime
import io
import json
import math
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
from contextlib import closing, ExitStack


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


def annotation_font(size):
    from PIL import ImageFont
    try:
        return ImageFont.truetype("DejaVuSans.ttf", size)
    except OSError:
        font = run(["fc-match", "-f", "%{file}", "sans-serif:lang=ru"], timeout=2).decode()
        return ImageFont.truetype(font, size)


def draw_edit(source, action):
    """Return a new, flattened RGB frame. Positions refer to the current crop."""
    from PIL import Image, ImageDraw, ImageFilter
    op = action.get("op")
    coords = action.get("box")
    ink = action.get("ink", "#ff584c")
    if (op not in ("arrow", "highlight", "crop", "text", "blur", "cover")
            or not isinstance(coords, list) or len(coords) != 4
            or not all(type(x) in (float, int) and 0 <= x <= 1 for x in coords)
            or not isinstance(ink, str) or not re.fullmatch("#[a-fA-F0-9]{6}", ink)):
        raise ToolError("edit")
    x, y, u, v = [round(n * side) for n, side in zip(coords, source.size * 2)]
    x0, x1 = sorted((x, u))
    y0, y1 = sorted((y, v))
    if op == "arrow" and math.hypot(u-x, v-y) < 2:
        raise ToolError("selection")
    if op not in ("text", "arrow") and (x1 == x0 or y1 == y0):
        raise ToolError("selection")
    box = x0, y0, x1, y1
    if op == "crop":
        return source.crop(box)
    image = source.copy()
    draw = ImageDraw.Draw(image, "RGBA")
    stroke = max(2, min(10, round(min(source.size) / 260)))
    if op == "blur":
        image.paste(source.crop(box).filter(ImageFilter.GaussianBlur(max(9, stroke*4))), box)
    elif op == "cover":
        image.paste((0, 0, 0), box)
    elif op == "highlight":
        draw.rectangle((x0, y0, x1-1, y1-1), fill=ink+"35", outline=ink, width=stroke)
    elif op == "arrow":
        distance = math.hypot(u-x, v-y)
        dx, dy = (u-x)/distance, (v-y)/distance
        head = min(5*stroke, distance*0.55)
        a, b = u-head*dx, v-head*dy
        draw.line((x, y, round(u-head*dx*0.5), round(v-head*dy*0.5)), fill=ink, width=stroke)
        draw.polygon([(u, v), (a+dy*head*0.52, b-dx*head*0.52),
                      (a-dy*head*0.52, b+dx*head*0.52)], fill=ink)
    elif op == "text":
        label = action.get("text")
        if not isinstance(label, str) or not label.strip() or len(label) > 160 or not label.isprintable():
            raise ToolError("text")
        font = annotation_font(max(16, min(64, round(min(image.size)/27))))
        outline = max(1, stroke//2)
        l, t, r, b = draw.textbbox((0, 0), label, font=font, stroke_width=outline)
        if r-l > image.width or b-t > image.height:
            raise ToolError("fit")
        at = (max(-l, min(x-l, image.width-r)), max(-t, min(y-t, image.height-b)))
        draw.text(at, label, font=font, fill=ink, stroke_width=outline, stroke_fill="#101010")
    return image


def screenshot_folder():
    try:
        location = Path(run(["xdg-user-dir", "PICTURES"], timeout=2).decode().strip())
        if location.is_absolute() and location != Path.home():
            return location / "Revelation"
    except (ToolError, UnicodeError):
        pass
    return Path.home() / "Pictures" / "Revelation"


def save_frame(image, directory):
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    stamp = datetime.now().strftime("Revelation-%Y%m%d-%H%M%S-%f")
    path = directory / (stamp + ".png")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(fd, "wb") as output:
            image.save(output, "PNG")
    except BaseException:
        path.unlink(missing_ok=True)
        raise
    return path


def edit_frame(path, state):
    from PIL import Image
    with Image.open(path) as opened:
        if opened.width * opened.height > 32_000_000:
            raise ToolError("size")
        image = opened.convert("RGB")
    image.info.clear()
    history = []
    # Alternating memfds give Qt a new URL for every preview. Only the final
    # flattened frame ever goes to disk or to the clipboard on explicit request.
    with ExitStack() as stack:
        files = [stack.enter_context(os.fdopen(os.memfd_create("revelation-preview", os.MFD_CLOEXEC), "w+b"))
                 for _ in range(2)]

        def preview():
            target = files[0]
            target.seek(0)
            target.truncate()
            small = image
            if image.width > 2048 or image.height > 1440:
                small = image.copy()
                small.thumbnail((2048, 1440), Image.Resampling.LANCZOS)
            small.save(target, "PNG", compress_level=1)
            target.flush()
            url = Path(f"/proc/{os.getpid()}/fd/{target.fileno()}").as_uri()
            emit(image=url, pw=image.width, ph=image.height, edits=len(history), **state)
            files.reverse()

        preview()
        for line in sys.stdin:
            if line.strip() == "close":
                return
            try:
                if len(line) > 4096:
                    raise ToolError("edit")
                action = json.loads(line)
                if not isinstance(action, dict):
                    raise ToolError("edit")
                op = action.get("op")
                if op == "save":
                    emit(saved=str(save_frame(image, screenshot_folder())))
                    continue
                if op == "copy":
                    png = io.BytesIO()
                    image.save(png, "PNG", compress_level=1)
                    run(["wl-copy", "--type", "image/png"], data=png.getvalue(), output=subprocess.DEVNULL)
                    emit(result="image")
                    continue
                if op in ("reset", "undo"):
                    previous = history[:-1] if op == "undo" else []
                    with Image.open(path) as original:
                        restored = original.convert("RGB")
                    restored.info.clear()
                    for item in previous:
                        restored = draw_edit(restored, item)
                    image, history = restored, previous
                else:
                    if len(history) >= 80:
                        raise ToolError("limit")
                    image = draw_edit(image, action)
                    history.append(action)
                preview()
            except ToolError as error:
                emit(error=str(error))
            except (ValueError, TypeError, OSError, ImportError, OverflowError):
                emit(error="edit")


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
    if mode == "edit":
        edit_frame(path, state)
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
    if len(sys.argv) != 4 or sys.argv[1] not in ("scan", "color", "lens", "edit"):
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
