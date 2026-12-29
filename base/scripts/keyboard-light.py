"""Screen, wallpaper or palette lighting for ASUS TUF and an optional USB Hi75."""
from dataclasses import dataclass, field
from functools import lru_cache
import json
import math
import os
from pathlib import Path
import re
import select
import shutil
import signal
import socket
import struct
import subprocess
import sys
import time

# Quickshell launches this script with Python's isolated mode.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import hi75
import tuf_lamp
sys.path.pop(0)

# OpenRGB SDK v3 keeps brightness and supports older and newer SDK servers.
# https://openrgb.org/sdk.html
ADDRESS = ("127.0.0.1", 6742)
HEADER = struct.Struct("<4sIII")
INT = struct.Struct("<I")
COUNT, DATA, VERSION, CLIENT, CHANGED = 0, 1, 40, 50, 100
LEDS, MODE = 1050, 1101
# Older OpenRGB releases used Keyboard. OpenRGB 1.1 reports this built-in
# backlight as Laptop, even though its controller name still ends in Keyboard.
KEYBOARD, LAPTOP = 5, 19
NAMES = {"asus tuf laptop keyboard", "asus tuf keyboard"}
MAX_PACKET = 4 * 1024 * 1024
# Sampling interval and exponential transition time in seconds.
TEMPO = {"soft": (0.8, 0.82), "normal": (0.4, 0.39), "fast": (0.22, 0.17)}


class Issue(Exception):
    """A short status code that Control translates locally."""


class Packet:
    def __init__(self, data):
        self.data = data
        self.pos = 0

    def take(self, size):
        if size < 0 or self.pos + size > len(self.data):
            raise Issue("protocol")
        self.pos += size
        return self.data[self.pos-size:self.pos]

    def u16(self):
        return int.from_bytes(self.take(2), "little")

    def u32(self):
        return int.from_bytes(self.take(4), "little")

    def text(self):
        return self.take(self.u16()).rstrip(b"\0").decode("utf-8", errors="replace")


@dataclass
class Keyboard:
    index: int
    name: str
    active: int
    direct: int
    modes: list
    colors: bytes
    identity: bytes = field(repr=False)

    @property
    def count(self):
        return len(self.colors)//4

    def solid(self, color):
        return (bytes(color) + b"\0") * self.count


def keyboard(data, index):
    """Read only the target keyboard. Never report serial, location or other devices."""
    cur = Packet(data)
    if cur.u32() != len(data):
        raise Issue("protocol")
    if cur.u32() not in (KEYBOARD, LAPTOP):
        return None
    name = cur.text()
    if name.strip().casefold() not in NAMES:
        return None
    for _ in range(5):  # vendor, description, version, serial, location
        cur.take(cur.u16())
    identity = data[8:cur.pos]  # Only used in memory to recognise a re-enumerated keyboard.
    total, active = cur.u16(), cur.u32()
    if total > 256 or active >= total:
        raise Issue("mode")
    modes, direct = [], None
    for i in range(total):
        start = cur.pos
        label = cur.text()
        # Preserve the exact mode's value, flags, ranges, speed, brightness,
        # direction, colour mode and palette for a non-persistent restore.
        cur.take(12 * 4)
        cur.take(4 * cur.u16())
        modes.append(data[start:cur.pos])
        if label.strip().casefold() == "direct":
            direct = i
    if direct is None:
        raise Issue("mode")
    for _ in range(cur.u16()):
        cur.take(cur.u16())  # name
        cur.take(16)  # type, min, max, count
        cur.take(cur.u16())  # optional matrix
    count = cur.u16()
    if not 1 <= count <= 2048:
        raise Issue("mode")
    for _ in range(count):
        cur.take(cur.u16())
        cur.take(4)
    if cur.u16() != count:
        raise Issue("protocol")
    colors = cur.take(4 * count)
    if cur.pos != len(data):
        raise Issue("protocol")
    return Keyboard(index, name, active, direct, modes, colors, identity)


class OpenRGB:
    def __init__(self, connection):
        self.sock = connection
        self.device = None
        self.original = None
        self.changed = False
        self.stale = False
        self.last = None
        self.reapply = False

    def send(self, index, kind, body=b""):
        self.sock.sendall(HEADER.pack(b"ORGB", index, kind, len(body)) + body)

    def read(self, size):
        data = bytearray()
        while len(data) < size:
            part = self.sock.recv(size - len(data))
            if not part:
                raise ConnectionError()
            data.extend(part)
        return bytes(data)

    def request(self, index, kind, body=b""):
        self.send(index, kind, body)
        magic, source, reply, size = HEADER.unpack(self.read(HEADER.size))
        if reply == CHANGED:
            self.stale = True
            raise Issue("detecting")
        if magic != b"ORGB" or source != index or reply != kind or size > MAX_PACKET:
            raise Issue("protocol")
        return self.read(size)

    def detect(self, previous=None):
        version = self.request(0, VERSION, INT.pack(3))
        if len(version) != 4 or INT.unpack(version)[0] < 3:
            raise Issue("protocol")
        self.send(0, CLIENT, b"Revelation Shell\0")
        result = self.request(0, COUNT)
        if len(result) != 4 or INT.unpack(result)[0] > 256:
            raise Issue("protocol")
        for index in range(INT.unpack(result)[0]):
            candidate = keyboard(self.request(index, DATA, INT.pack(3)), index)
            if candidate:
                self.device = self.original = candidate
                if previous:
                    original, last = previous
                    # A USB hotplug can move the same keyboard to a new index.
                    # Keep its original state only while our last colour is intact.
                    if (candidate.identity == original.identity and candidate.modes == original.modes
                            and candidate.active == candidate.direct and candidate.colors == original.solid(last)):
                        self.original, self.last = previous
                        self.changed = True
                return
        raise Issue("keyboard")

    def mode(self, index):
        record = self.device.modes[index]
        self.send(self.device.index, MODE, struct.pack("<II", 8+len(record), index) + record)

    def leds(self, colors):
        self.send(self.device.index, LEDS, struct.pack("<IH", 6+len(colors), self.device.count) + colors)

    def readable(self):
        # No replies are expected while streaming. A hotplug notification
        # invalidates every numeric device index, including the old keyboard.
        return bool(select.select([self.sock], [], [], 0)[0])

    def update(self, color):
        if self.stale or self.readable():
            self.stale = True
            raise Issue("detecting")
        if self.last == color and not self.reapply:
            return
        # The SDK stores the last command, not the physical state. The
        # controller can reset without a hotplug or a change of palette.
        if self.reapply or (not self.changed and self.device.direct != self.device.active):
            self.mode(self.device.direct)
        self.changed = True
        self.leds(self.device.solid(color))
        self.last = color
        self.reapply = False

    def close(self, managed=False):
        try:
            if self.changed:
                if self.stale or self.readable():
                    return (self.original, self.last) if self.last is not None else None
                self.leds(self.original.colors)
                if self.original.active != self.original.direct:
                    self.mode(self.original.active)
                if managed:
                    # Updates have no acknowledgement. Let our server process
                    # both packets before terminating it on shutdown.
                    self.sock.settimeout(0.4)
                    self.request(0, COUNT)
        except (Issue, OSError):
            pass
        finally:
            self.sock.close()


def pixels(ppm):
    # The first pixel can itself start with a whitespace byte.
    match = re.match(rb"P6\s+(\d{1,4})\s+(\d{1,4})\s+255(?:\r\n|\s)", ppm)
    if not match:
        raise Issue("capture")
    count = int(match[1])*int(match[2])
    if not 0 < count <= 65536 or len(ppm) - match.end() != count*3:
        raise Issue("capture")
    return ppm[match.end():]


def screen_color(data, style, brightness, brighten=True):
    """RMS intensity, optionally favouring a broad hue over neutral text and small highlights."""
    bins = [[0, 0, 0, 0, 0] for _ in range(12)]
    red = green = blue = 0
    count = len(data)//3
    for r, g, b in struct.iter_unpack("BBB", data):
        red += r*r
        green += g*g
        blue += b*b
        if style == "average":
            continue
        peak = max(r, g, b)
        spread = peak-min(r, g, b)
        if spread < 14 or peak < 25:
            continue
        if peak == r:
            hue = (g-b)/spread
        elif peak == g:
            hue = 2+(b-r)/spread
        else:
            hue = 4+(r-g)/spread
        bucket = bins[round(2*hue) % 12]
        # Choose the hue by coverage as before. Prefer lighter samples only
        # within that hue, so a small bright icon cannot win the whole frame.
        bucket[0] += spread
        shade = spread * (peak + 64) if brighten else spread
        bucket[1] += r*shade
        bucket[2] += g*shade
        bucket[3] += b*shade
        bucket[4] += shade
    base = [math.sqrt(total/count) for total in (red, green, blue)]
    if style == "dominant":
        scores = [row[0] + (bins[i-1][0]+bins[(i+1)%12][0])*0.5 for i, row in enumerate(bins)]
        peak = scores.index(max(scores))
        group = [bins[peak-1], bins[peak], bins[(peak+1)%12]]
        weight = sum(row[0] for row in group)
        if weight:
            # Strong accent areas win. A lone bright icon in a black frame
            # must not light up the entire keyboard.
            # Near a tie, blend towards the average. One changing pixel
            # between two large colour regions should not flip the light.
            rival = max(score for i, score in enumerate(scores) if 1 < (i-peak) % 12 < 11)
            lead = min(1, 2 * (scores[peak] - rival) / scores[peak])
            mix = min(1, weight/(count*48)) * min(1, weight/sum(row[0] for row in bins)*1.65) * lead
            shades = sum(row[4] for row in group)
            for i in range(3):
                base[i] += mix*(sum(row[i+1] for row in group)/shades-base[i])
    # Raise midtones by up to 51 levels, preserving the ratios between RGB
    # channels. Leave near-black and highlights alone, then apply the user's cap.
    peak = max(base)
    gain = 1.0
    if brighten and 12 < peak < 240:
        gain += (peak-12) * (240-peak) / (256*peak)
    return tuple(round(channel*gain*brightness/100) for channel in base)


def smooth(current, target, elapsed, duration):
    if current is None:
        return target
    blend = 1 - math.exp(-max(0, min(elapsed, 0.45))/duration)
    return tuple(goal if abs(goal-start) <= 2 else start+(goal-start)*blend
                 for start, goal in zip(current, target))


def hex_color(value):
    if not isinstance(value, str) or not re.fullmatch(r"#[a-fA-F0-9]{6}", value):
        raise ValueError("color")
    return tuple(bytes.fromhex(value[1:]))


def scaled(rgb, brightness):
    return tuple(round(v*brightness/100) for v in rgb)


def calibrate(rgb, config):
    """Adjust HSV saturation at fixed peak, balance channels, then respect both limits."""
    tuning = config["calibration"]
    peak = max(rgb)
    ceiling = round(255*config["brightness"]/100)
    floor = min(ceiling, round(255*tuning["minimum"]/100))
    if not peak and floor:
        # Black has no hue. A positive floor deliberately keeps the keys legible.
        rgb = (floor,)*3
        peak = floor
    strength = tuning["saturation"]/100
    channels = [max(0, peak - (peak - v)*strength)*tuning[key]/100
                for key, v in zip(("red","green","blue"), rgb)]
    brightest = max(channels)
    if not brightest:
        return (0, 0, 0)
    factor = max(floor, min(ceiling, brightest))/brightest
    return tuple(round(v*factor) for v in channels)


def overlay(base, color, kind, elapsed):
    """Two gentle pulses or a one-second layout cue. Return the exact base at the end."""
    if kind == "notice":
        if elapsed >= 1.36:
            return None
        amount = math.sin(math.pi*elapsed/0.68)**2
        # Keep both pulses visible even on a matching background.
        if max(abs(a-b) for a, b in zip(color, base)) < 32:
            color = tuple(0.42*v for v in color)
    else:
        if elapsed >= 1:
            return None
        portion = max(0.0, min(1.0, elapsed/0.12, (1-elapsed)/0.24))
        amount = portion*portion*(3-2*portion)
    return tuple(round(a+(b-a)*amount) for a, b in zip(base, color))


def capture(config):
    scale = min(1.0, 48/config["width"])
    # A single named Wayland output, streamed as a small uncompressed image.
    # Never use grim's default file output, even on errors.
    try:
        result = subprocess.run(["grim", "-o", config["output"], "-s", f"{scale:.6f}", "-t", "ppm", "-"],
                                timeout=1.5, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        raise Issue("grim") from None
    except (OSError, subprocess.TimeoutExpired):
        raise Issue("capture") from None
    if result.returncode:
        raise Issue("capture")
    return screen_color(pixels(result.stdout), config["style"], config["brightness"], config["brighten"])


@lru_cache(maxsize=1)
def wallpaper_colors(path, revision, ascii_ink):
    """Keep just the two tones for this revision, even when a PNG slot is reused."""
    try:
        from PIL import Image
    except ImportError:
        raise Issue("pillow") from None
    try:
        if not Path(path).is_file():
            raise Issue("wallpaper")
        with Image.open(path, formats=("JPEG", "PNG", "WEBP")) as source:
            if ascii_ink:
                # Sample actual strokes. Averaging them with black gutters
                # would make a sparse glyph set look almost unlit.
                size = (min(191, source.width), min(127, source.height))
                data = source.resize(size, Image.Resampling.NEAREST).convert("RGB").tobytes()
                black = b"\0\0\0"
                data = b"".join(pixel for pixel, in struct.iter_unpack("3s", data) if pixel != black) or black
            else:
                source.thumbnail((96, 96), Image.Resampling.BOX)
                rgba = source.convert("RGBA")
                sample = Image.new("RGB", rgba.size)
                sample.paste(rgba, mask=rgba.getchannel("A"))
                data = sample.tobytes()
    except (OSError, ValueError, SyntaxError, Image.DecompressionBombError):
        raise Issue("wallpaper") from None
    return tuple(screen_color(data, "dominant", 100, brighten) for brighten in (False, True))


def settings(data):
    if not isinstance(data, dict):
        raise ValueError()
    style = data.get("style")
    if style not in ("average", "palette", "wallpaper"):
        style = "dominant"
    output = style if style in ("palette", "wallpaper") else data.get("output")
    if not isinstance(output, str) or not re.fullmatch(r"[\w.:-]{1,96}", output) or output.startswith("-"):
        raise ValueError()
    wallpaper = None
    if style == "wallpaper":
        image = data.get("wallpaper")
        if not isinstance(image, dict):
            image = {}
        path, revision = image.get("path"), image.get("revision")
        wallpaper = (path if isinstance(path, str) and os.path.isabs(path) else "",
                     revision if isinstance(revision, str) else "", image.get("ascii") is True)
    width, level = data.get("width"), data.get("brightness")
    raw = data.get("calibration")
    def setting(key, default, maximum):
        value = raw.get(key) if isinstance(raw, dict) else None
        return value if type(value) is int and 0 <= value <= maximum else default
    return dict(output=output,
                openrgb=data.get("openrgb") is True,
                hi75=data.get("hi75") is True,
                palette=hex_color(data.get("color")) if style == "palette" else None,
                wallpaper=wallpaper,
                calibration=dict(minimum=setting("minimum", 0, 100), saturation=setting("saturation", 100, 200),
                                 **{k:setting(k, 100, 150) for k in ("red","green","blue")}),
                width=width if type(width) is int and 128 <= width <= 16384 else 1920,
                brightness=level if type(level) is int and 10 <= level <= 100 else 80,
                brighten=data.get("brighten") is not False,
                style=style,
                tempo=data.get("tempo") if data.get("tempo") in ("soft", "fast") else "normal",
                start=data.get("start") is True, eco=data.get("eco") is True)


def gui_running():
    # Avoid a second hardware scan if the user already has the GUI open.
    for name in Path("/proc").glob("[0-9]*/comm"):
        try:
            if name.stat().st_uid == os.getuid() and name.read_bytes().strip().lower() == b"openrgb":
                return True
        except OSError:
            continue
    return False


class Server:
    """Use an existing server or own exactly one optional loopback-only child."""
    def __init__(self):
        self.child = None
        self.started = 0
        self.connected = False

    def connection(self, allow_start):
        try:
            conn = socket.create_connection(ADDRESS, timeout=1.25)
            if self.child and self.child.poll() is not None:
                self.close()  # A separately launched server took over the port.
            self.connected = self.child is not None
            return conn
        except ConnectionRefusedError:
            pass
        except OSError:
            raise Issue("server") from None
        if not allow_start:
            raise Issue("server")
        if self.child:
            age = time.monotonic() - self.started
            if self.child.poll() is None:
                raise Issue("starting" if age < 16 else "server")
            # Recover a previously working server, but never loop hardware
            # detection on a failed startup. Control also has a manual retry.
            if not self.connected or age < 10:
                raise Issue("server")
            self.close()
        program = shutil.which("openrgb")
        if not program:
            raise Issue("install")
        if gui_running():
            raise Issue("gui")
        self.child = subprocess.Popen([program, "--noautoconnect", "--server", "--server-host", ADDRESS[0],
                                       "--server-port", str(ADDRESS[1]), "--loglevel", "2"],
                                      stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.started = time.monotonic()
        raise Issue("starting")

    def close(self):
        if self.child and self.child.poll() is None:
            self.child.terminate()
            try:
                self.child.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.child.kill()
                self.child.wait(timeout=1)
        self.child = None
        self.connected = False


class Light:
    def __init__(self):
        self.config = None
        self.server = Server()
        self.rgb = None
        self.lamp = None
        self.lamp_status = ""
        self.mirror = None
        self.mirror_failed = False
        self.interrupted = None
        self.current = self.target = None
        self.sampled = None
        self.cue = None
        self.last_notice = -math.inf
        self.previous = self.next_sample = self.next_step = 0
        self.still = 0
        self.status = None

    @property
    def driver(self):
        return self.lamp or self.rgb

    def connect(self):
        # Some TUF laptops expose a working LampArray AND a legacy WMI
        # controller which acknowledges RGB writes with no visible result.
        node = tuf_lamp.find_device()
        self.lamp_status = ""
        if node and self.config["openrgb"]:
            self.lamp_status = "disabled"
        elif node:
            try:
                self.lamp = tuf_lamp.TufLamp(node)
                self.lamp_status = "active"
            except PermissionError:
                self.lamp_status = "access"
            except OSError:
                self.lamp_status = "unavailable"
        if self.lamp:
            self.server.close()
            self.current = None
        else:
            self.rgb = OpenRGB(self.server.connection(self.config["start"]))
            self.rgb.detect(self.interrupted)
            self.current = tuple(self.rgb.device.colors[:3])
        self.interrupted = None
        self.next_sample = 0
        self.previous = time.monotonic()-0.1

    def report(self, state, color=None):
        data = {"state": state, "output": self.config["output"], "managed": self.server.child is not None}
        if self.lamp_status:
            data["lamp"] = self.lamp_status
        if self.lamp:
            data["device"] = self.lamp.name
        elif self.rgb and self.rgb.device:
            data["device"] = self.rgb.device.name
        if color is not None:
            data["color"] = "#" + bytes(color).hex()
        self.publish(data)

    def publish(self, data):
        if self.mirror:
            data = dict(data, hi75=self.mirror.state)
        elif self.mirror_failed:
            data = dict(data, hi75="error")
        if data != self.status:
            print(json.dumps(data, separators=(",", ":")), flush=True)
            self.status = data

    def update(self, color):
        self.driver.update(color)
        if self.mirror:
            self.mirror.update(color)
        elif self.config["hi75"] and not self.mirror_failed:
            try:
                self.mirror = hi75.Mirror(color)
            except (OSError, RuntimeError):
                self.mirror_failed = True

    def stop_mirror(self):
        if self.mirror:
            self.mirror.close()
            self.mirror = None
        self.mirror_failed = False

    def disconnect(self):
        self.stop_mirror()
        if self.lamp:
            self.lamp.close()
            self.lamp = None
            self.lamp_status = ""
        if self.rgb:
            interrupted = self.rgb.close(managed=self.server.child is not None)
            if self.rgb.device:
                self.interrupted = interrupted
            self.rgb = None
        self.current = self.target = None
        self.sampled = self.cue = None
        self.still = 0

    def close(self):
        self.disconnect()
        self.server.close()

    def configure(self, line):
        if line == b"retry":
            if not self.config:
                return
            self.cue = None
            if self.mirror_failed or (self.mirror and self.mirror.state != "active"):
                self.stop_mirror()
            if self.lamp_status in ("access", "unavailable"):
                self.disconnect()  # The user may have just installed the udev rule.
            elif self.driver:
                self.driver.reapply = True
            if self.config["style"] == "wallpaper":
                wallpaper_colors.cache_clear()
            if self.server.child and self.server.child.poll() is not None:
                self.server.close()
        else:
            data = json.loads(line)
            if isinstance(data, dict) and "event" in data:
                self.flash(data["event"], data.get("color"))
                return
            config = settings(data)
            if not config["hi75"]:
                self.stop_mirror()
            if (self.driver and self.sampled is not None and self.target is not None and self.config
                    and config["hi75"] != self.config["hi75"]
                    and config == dict(self.config, hi75=config["hi75"])):
                # Attaching a second keyboard only needs the current colour.
                self.config = config
                self.status = None
                self.next_step = 0
                return
            if self.config and (config["openrgb"] != self.config["openrgb"]
                                or (self.config["start"] and not config["start"] and self.server.child)):
                self.close()
            if (self.driver and self.sampled is not None and self.config and
                    self.config["calibration"] != config["calibration"] and
                    all(config[k] == self.config[k] for k in config if k != "calibration")):
                # Reuse the current sample during a slider drag. No extra captures.
                self.config = config
                self.cue = None
                self.current = self.target = calibrate(self.sampled, config)
                self.status = None
                self.next_step = 0
                return
            self.config = config
            self.sampled = None
            self.cue = None
        self.status = None  # Control also requests a fresh report for an unchanged colour.
        self.still = 0
        self.next_sample = self.next_step = 0

    def flash(self, kind, value):
        if not self.driver or self.target is None or kind not in ("notice", "layout"):
            return
        now = time.monotonic()
        if kind == "notice":
            if self.cue or now - self.last_notice < 2:
                return
            self.last_notice = now
        color = scaled(hex_color(value), self.config["brightness"])
        self.cue = (kind, calibrate(color, self.config), now)
        self.next_step = 0

    def step(self, input_fd):
        config = self.config
        if not self.driver:
            self.connect()
        interval, fade = TEMPO[config["tempo"]]
        if config["eco"]:
            interval, fade = 1.5, 0.7
        sample = not self.cue and time.monotonic() >= self.next_sample
        if sample:
            # Do not start a capture during a stop, privacy or output change.
            if select.select([input_fd], [], [], 0)[0]:
                return
            if config["style"] == "wallpaper":
                tones = wallpaper_colors(*config["wallpaper"])
                self.sampled = scaled(tones[config["brighten"]], config["brightness"])
            elif config["style"] == "palette":
                self.sampled = scaled(config["palette"], config["brightness"])
            else:
                self.sampled = capture(config)
            color = calibrate(self.sampled, config)
            if select.select([input_fd], [], [], 0)[0]:
                return
            static = config["style"] in ("palette", "wallpaper")
            if (self.target and not static and self.status
                    and max(abs(a-b) for a, b in zip(self.target, color)) <= 2):
                self.still += 1
            else:
                self.still = 0
                self.target = color
            self.next_sample = (math.inf if static else
                                time.monotonic() + (min(1.5, 2*interval) if self.still >= 8 else interval))
        now = time.monotonic()
        self.current = smooth(self.current, self.target, now-self.previous, fade)
        self.previous = now
        actual = tuple(round(v) for v in self.current)
        if self.cue:
            kind, color, started = self.cue
            frame = overlay(actual, color, kind, now-started)
            if frame is not None:
                self.update(frame)
                self.next_step = now + (0.10 if config["eco"] else 0.05)
                return
            self.cue = None
        self.update(actual)
        if sample or actual == self.target:
            self.report("sync", actual)
        self.next_step = self.next_sample if actual == self.target else min(
            self.next_sample, now + (0.25 if config["eco"] else 0.1))

    def run(self, fd):
        buf = b""
        while True:
            sockets = [fd]
            if self.rgb:
                sockets.append(self.rgb.sock)
            if self.mirror:
                sockets.append(self.mirror.reader)
            wait = (max(0, self.next_step - time.monotonic())
                    if self.config and math.isfinite(self.next_step) else None)
            ready = select.select(sockets, [], [], wait)[0]
            if fd in ready:
                chunk = os.read(fd, 8192)
                if not chunk:
                    return
                buf += chunk
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    if line == b"stop":
                        return
                    self.configure(line)
                if len(buf) > 4096:
                    return
                continue
            if self.mirror and self.mirror.reader in ready:
                # Only connection changes arrive here. No extra captures,
                # ASUS writes or periodic IPC for static colours.
                if not os.read(self.mirror.reader, 4096):
                    self.stop_mirror()
                    self.mirror_failed = True
                if self.status:
                    self.publish(self.status)
                continue
            if ready:
                self.rgb.stale = True
                self.disconnect()
                self.next_step = time.monotonic()+0.5
                self.report("detecting")
                continue
            try:
                self.step(fd)
            except (Issue, OSError) as exc:
                code = str(exc) if isinstance(exc, Issue) else ("lamp" if self.lamp else "server")
                if code in ("wallpaper", "pillow"):
                    self.stop_mirror()
                    # Keep the current light steady and the SDK connected.
                    # Wait for a new frame or Retry, never sample the screen.
                    self.report(code)
                    self.next_step = self.next_sample = math.inf
                    continue
                self.disconnect()
                if code == "keyboard" and self.server.child and time.monotonic() - self.server.started < 12:
                    code = "detecting"  # The SDK can open its port before detection finishes.
                self.report(code)
                delay = 0.5 if code in ("starting", "detecting") else 2 if code == "capture" else 10
                self.next_step = self.next_sample = time.monotonic()+delay


def finish(*_):
    raise SystemExit(0)


if __name__ == "__main__":
    service = Light()
    signal.signal(signal.SIGTERM, finish)
    signal.signal(signal.SIGHUP, finish)
    try:
        service.run(sys.stdin.fileno())
    except (ValueError, BrokenPipeError, KeyboardInterrupt):
        pass
    finally:
        service.close()
