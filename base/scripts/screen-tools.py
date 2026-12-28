#!/usr/bin/env python3
"""On-demand Revelation capture and editing. Frames stay in Linux memfds."""
from collections import Counter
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
MAX_PIXELS = 32_000_000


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


def load_rgb(source, limit):
    """Decode one independent frame without keeping another copy for undo."""
    from PIL import Image
    with Image.open(source) as opened:
        if opened.width * opened.height > limit:
            raise ToolError("size")
        opened.load()
        image = opened if opened.mode == "RGB" else opened.convert("RGB")
    image.info.clear()
    return image


def edit_frame(path, state):
    from PIL import Image

    def restore(actions):
        restored = load_rgb(path, MAX_PIXELS)
        for item in actions:
            restored = draw_edit(restored, item)
        return restored

    history = []
    image = restore(history)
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
            if state.get("longShot"):
                scale = min(1, 1920/image.width, 12000/image.height,
                            math.sqrt(8_000_000 / (image.width*image.height)))
                if scale < 1:
                    small = image.resize((max(1, round(image.width*scale)), round(image.height*scale)),
                                         Image.Resampling.LANCZOS)
            elif image.width > 2048 or image.height > 1440:
                small = image.copy()
                small.thumbnail((2048, 1440), Image.Resampling.LANCZOS)
            small.save(target, "PNG", compress_level=1)
            if small is not image:
                small.close()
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
                    with io.BytesIO() as png:
                        image.save(png, "PNG", compress_level=1)
                        run(["wl-copy", "--type", "image/png"], data=png.getvalue(), output=subprocess.DEVNULL)
                    emit(result="image")
                    continue
                if op in ("reset", "undo"):
                    previous = history[:-1] if op == "undo" else []
                    image, history = restore(previous), previous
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


def scroll_signature(image):
    """Shrink only horizontally. Ignore scroll bars and preserve single-row moves."""
    from PIL import Image
    margin = image.width // 25
    return image.resize((192, image.height), Image.Resampling.BOX,
                        box=(margin, 0, image.width-margin, image.height))


def row_votes(a, b, stride, width, limit):
    """Each distinct run of identical rows votes for one displacement."""
    def positions(data, lane):
        index = {}
        previous = None
        for pos in range(lane, len(data), stride):
            key = data[pos:pos+width]
            if key == previous:
                continue
            previous = key
            index[key] = None if key in index else pos
        return index

    votes = Counter()
    for lane in range(0, stride, width):
        previous = positions(a, lane)
        for key, pos in positions(b, lane).items():
            match = previous.get(key)
            if match is not None and pos is not None:
                shift = (match-pos)//stride
                if shift and abs(shift) <= limit:
                    votes[shift] += 1
    return votes


def scroll_shift(old, new, limit):
    from PIL import Image, ImageChops, ImageFilter
    width = old.width
    stride = width * 3
    a, b = old.tobytes(), new.tobytes()
    if a == b:
        return 0

    def middle(dy, max_inset):
        overlap = old.height-abs(dy)
        inset = min(overlap//6, max_inset)
        return max(dy, 0)+inset, max(-dy, 0)+inset, overlap-2*inset

    # Native-resolution frames normally agree exactly in the middle.
    exact = row_votes(a, b, stride, stride//3, limit).most_common(3)
    if exact and exact[0][1] >= 5:
        dy = exact[0][0]
        x, y, length = middle(dy, old.height)
        if a[stride*x:stride*(x+length)] == b[stride*y:stride*(y+length)]:
            return dy

    # Fractional scaling can give different pixel values to the same line.
    # Look for quantized matches too. Rank the short list by the actual
    # overlapping content, not by repeated glyphs or blank lines.
    radius = 12
    blurred = [img.convert("L").filter(ImageFilter.BoxBlur((0, radius))) for img in (old, new)]
    # Exclude the padding introduced at the edges by the vertical filter.
    inside = (0, radius, width, old.height-radius)
    table = [i//4 for i in range(256)]
    quantized = [img.crop(inside).point(table).tobytes() for img in blurred]
    coarse = row_votes(*quantized, width, 8, limit)
    candidates = exact + coarse.most_common(6)
    options = {dy for dy, votes in candidates if votes >= 5}
    if not options:
        return None
    first, second = [img.filter(ImageFilter.BoxBlur((0, 2))) for img in blurred]

    def error(dy):
        x, y, length = middle(dy, 16)
        diff = ImageChops.difference(first.crop((0, x, width, x+length)), second.crop((0, y, width, y+length)))
        # A tiny changed column (e.g. line numbers in a log) can be the
        # only visible difference between entirely separate parts of a page.
        if max(diff.resize((width, 1), Image.Resampling.BOX).tobytes()) > 2:
            return math.inf
        return sum(i*i*n for i, n in enumerate(diff.histogram())) / (width*length)

    scores = sorted((error(dy), dy) for dy in {d for d, votes in candidates if votes >= 2})
    best, shift = scores[0]
    if shift not in options or best > 12 or best >= 0.75*error(0):
        return None
    if any(abs(other-shift) > 1 and score <= best*1.3+0.1 for score, other in scores[1:]):
        return None
    return shift


def scroll_match(old, new, skip, saved):
    """Find a downward translation, then a clean seam inside its overlap."""
    from PIL import ImageChops, Image
    height = old.height
    limit = height - skip - max(24, (height-skip) // 5)
    if limit < 1:
        return "overlap"
    box = (0, skip, old.width, height)
    shift = scroll_shift(old.crop(box), new.crop(box), limit)
    if shift is None:
        return "overlap"
    if shift == 0:
        return "still"
    if shift < 0:
        return "back"
    # The translation must explain most of the overlap. A matching icon
    # or a moving timestamp alone is insufficient evidence of a page scroll.
    end = height-shift
    overlap = new.crop((0, skip, old.width, end))

    def errors(offset):
        diff = ImageChops.difference(old.crop((0, skip+offset, old.width, end+offset)), overlap)
        return diff.convert("L").resize((1, overlap.height), Image.Resampling.BOX).tobytes()

    moved, stationary = errors(shift), errors(0)
    improved = sum(x+2 < y and x <= 5 for x, y in zip(moved, stationary))
    worse = sum(y+2 < x and x > 5 for x, y in zip(moved, stationary))
    if (improved < 5 or improved <= worse or
            sum(v <= 5 for v in moved) < len(moved)*0.65):
        return "overlap"
    # Cut near the middle of matching content, away from sticky headers
    # and footers. Never overwrite rows already committed to the memfd.
    first = max(3, saved-shift-skip)
    seams = (i for i in range(first, len(moved)-3) if max(moved[i-3:i+3]) <= 5)
    cut = min(seams, key=lambda i: abs(2*i-len(moved)), default=None)
    if cut is None:
        return "overlap"
    return shift, skip+cut


class ScrollShot:
    """Keep a single pending viewport and append lossless RGB strips in RAM."""
    def __init__(self, stream, first):
        self.stream = stream
        self.frame = first
        self.signature = scroll_signature(first)
        self.height = first.height
        self.start = 0
        self.count = 1
        self.header()

    def header(self):
        # Fixed-width PPM header so finalizing only replaces the height.
        self.stream.seek(0)
        self.stream.write(f"P6\n{self.frame.width} {self.height:010d}\n255\n".encode("ascii"))

    def strip(self, bottom):
        for top in range(self.start, bottom, 256):
            self.stream.write(self.frame.crop((0, top, self.frame.width, min(top+256, bottom))).tobytes())

    def append(self, image, skip=0):
        if image.size != self.frame.size:
            return "changed"
        signature = scroll_signature(image)
        match = scroll_match(self.signature, signature, skip, self.start)
        if isinstance(match, str):
            return match
        shift, cut = match
        if (self.height+shift)*image.width > MAX_PIXELS or self.count >= 200:
            return "limit"
        self.strip(shift+cut)
        self.start = cut
        self.height += shift
        self.count += 1
        self.frame, self.signature = image, signature
        return "added"

    def finish(self):
        self.strip(self.frame.height)
        self.header()
        self.stream.flush()


def scroll_capture(args, state, fd):
    if state["w"] < 64 or state["h"] < 128:
        raise ToolError("selection")
    if state["w"]*state["h"] > 12_000_000:
        raise ToolError("size")
    with os.fdopen(os.dup(fd), "wb") as result, os.fdopen(
            os.memfd_create("revelation-viewport", os.MFD_CLOEXEC), "w+b") as buf:

        def grab():
            buf.seek(0)
            buf.truncate()
            run(["grim", *args, "-t", "ppm", "-"], output=buf, timeout=5)
            buf.seek(0)
            return load_rgb(buf, 12_000_000)

        shot = ScrollShot(result, grab())
        status = "ready"
        while True:
            emit(scroll=True, status=status, count=shot.count, pw=shot.frame.width, ph=shot.height, **state)
            command = sys.stdin.readline(64).strip()
            if not command or command == "close":
                return False
            if command == "done":
                break
            request = re.fullmatch(r"(next|finish) (\d{1,5})", command)
            if not request:
                continue
            if status in ("limit", "changed", "failed"):
                if request[1] == "finish":
                    break
                continue
            # If there is no space for the toolbar outside the selection,
            # exclude its rows after the first, unobstructed frame.
            skip = math.ceil(int(request[2])*shot.frame.height/state["h"])
            try:
                frame = grab()
            except (ToolError, ValueError, OSError):
                status = "failed"
            else:
                status = shot.append(frame, skip)
                del frame
            if request[1] == "finish":
                break
        shot.finish()
        state.update(longShot=True, frames=shot.count, lastStatus=status)
    return True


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
    if mode == "scroll":
        if scroll_capture(args, state, fd):
            edit_frame(path, state)
        return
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
    if len(sys.argv) != 4 or sys.argv[1] not in ("scan", "color", "lens", "edit", "scroll"):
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
