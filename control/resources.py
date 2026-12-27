"""Local, on-demand process accounting and read-only disk usage for Control."""
import heapq
import json
import os
from pathlib import Path
import stat
import sys
import time
from urllib.parse import unquote, urlsplit

TICKS = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
PROFILE = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "quickshell/kiroshi"
CONTROL = Path(__file__).resolve().parent
HELPERS = {"kiroshi-telemetry": "telemetry", "kiroshi-audio": "audio", "kiroshi-tags": "windows",
           "kiroshi-layout": "windows", "kiroshi-wallpaper-list": "wallpaper",
           "kiroshi-palette": "wallpaper", "kiroshi-control": "control"}
CHILDREN = {"mmsg": "windows", "pactl": "audio", "pw-dump": "audio",
            "cava": "spectrum", "grim": "capture", "slurp": "capture", "tesseract": "capture",
            "zbarimg": "capture", "checkupdates": "widgets", "ping": "widgets"}


def category(args, proc):
    if not args:
        return None
    exe = Path(args[0]).name
    if exe in HELPERS:
        return HELPERS[exe]
    if exe in ("qs", "quickshell"):
        if "ipc" in args or "kill" in args:
            return None
        for flag, value in zip(args, args[1:]):
            if flag in ("-c", "--config") and value == "kiroshi":
                return "shell"
            if flag in ("-p", "--path"):
                path = Path(value)
                if path in (CONTROL, CONTROL / "shell.qml") or (
                    path.name == "shell.qml" and path.parent.name == "control"
                    and "kiroshi-control" in path.parts
                ):
                    return "control"
                if path in (PROFILE, PROFILE / "shell.qml"):
                    return "shell"
                if path.parent == PROFILE / "kiroshi-lock" or path == PROFILE / "kiroshi-lock":
                    return "lock"
    if exe == "swaybg" and b"KIROSHI_SWAYBG=1" in (proc / "environ").read_bytes().split(b"\0"):
        return "wallpaper"
    if exe.startswith("python") or exe in ("bash", "sh"):
        script = next((Path(s) for s in args[1:] if not s.startswith("-")), None)
        if script is not None and script.parent == CONTROL:
            return "monitor" if script.name == "resources.py" else "control"
        if script is not None and script.parent in (PROFILE / "scripts", CONTROL.parent / "base/scripts"):
            if script.name in ("screen-tools.py", "keyboard-light.py"):
                return "capture"
            if script.name in ("layout-fix.py", "workspace.py", "window-stats.py", "display-rate.py"):
                return "windows"
            return "wallpaper" if "wallpaper" in script.name or "palette" in script.name else "widgets"
    return None


def process_table(procfs):
    table = {}
    for entry in procfs.iterdir():
        if not entry.name.isdigit():
            continue
        try:
            if entry.stat().st_uid != os.getuid():
                continue
            raw = (entry / "stat").read_bytes()
            fields = raw.rsplit(b")", 1)[1].split()
            comm = raw.split(b"(", 1)[1].rsplit(b")", 1)[0].decode(errors="replace")
            if comm not in CHILDREN and not comm.startswith(("qs", "quickshell", "kiroshi-", "swaybg",
                                                            "python", "bash", "sh")):
                continue
            args = [os.fsdecode(s) for s in (entry / "cmdline").read_bytes().rstrip(b"\0").split(b"\0")]
            name = category(args, entry)
            if not name and comm not in CHILDREN:
                continue
            table[int(entry.name)] = dict(parent=int(fields[1]), start=int(fields[19]), name=name,
                                          ticks=int(fields[11])+int(fields[12]), rss=int(fields[21])*PAGE,
                                          comm=comm)
        except (OSError, ValueError, IndexError):
            continue
    return table


def snapshot(previous=None, procfs=Path("/proc"), now=None):
    table = process_table(procfs)
    now = time.monotonic() if now is None else now
    rows, current = {}, {}
    rss = False
    for pid, info in table.items():
        name = info["name"]
        if not name and table.get(info["parent"], {}).get("name"):
            name = CHILDREN.get(info["comm"])
        if not name:
            continue
        ident = (pid, info["start"])
        old = (previous or {}).get(ident)
        current[ident] = (now, info["ticks"])
        cpu = None
        if old and now > old[0] and old[1] <= info["ticks"]:
            cpu = 100 * (info["ticks"]-old[1]) / ((now-old[0])*TICKS)
        try:
            with (procfs / str(pid) / "smaps_rollup").open() as data:
                memory = next(int(line.split()[1])*1024 for line in data if line.startswith("Pss:"))
        except (StopIteration, OSError, IndexError, ValueError):
            memory = max(0, info["rss"])
            rss = True
        row = rows.setdefault(name, dict(name=name, cpu=None, bytes=0, count=0))
        row["count"] += 1
        row["bytes"] += memory
        if cpu is not None:
            row["cpu"] = (row["cpu"] or 0) + cpu
    for row in rows.values():
        if row["cpu"] is not None:
            row["cpu"] = round(row["cpu"], 1)
    return {"rows": sorted(rows.values(), key=lambda r: -r["bytes"]), "rss": rss}, current


def local_path(url):
    if url == "home":
        return Path.home()
    parsed = urlsplit(url)
    if parsed.scheme != "file" or parsed.netloc not in ("", "localhost") or parsed.query or parsed.fragment:
        raise ValueError("local")
    path = Path(unquote(parsed.path))
    if not path.is_absolute() or ".." in path.parts:
        raise ValueError("local")
    return path


def mounts():
    try:
        lines = Path("/proc/self/mountinfo").read_text().splitlines()
        return {Path(row.split()[4].replace(r"\040", " ").replace(r"\011", "\t")
                     .replace(r"\012", "\n").replace(r"\134", "\\")) for row in lines}
    except (OSError, UnicodeError, IndexError):
        return set()


def disk_usage(root, limit=24, tree=False):
    # Track only hard-linked files, plus the largest immediate children.
    # Opening directories relative to an fd with O_NOFOLLOW prevents loops
    # through symlinks even if a file is replaced during a long scan.
    root = root.resolve(strict=True)
    device = root.stat().st_dev
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
    hardlinks = set()
    boundaries = mounts()
    skipped = 0

    def walk(fd, parent, depth):
        nonlocal skipped
        subtotal = count = 0
        biggest = []
        keep = limit if not depth else (8 if depth == 1 else 5) if tree and depth < 3 else 0
        with os.scandir(fd) as entries:
            for entry in entries:
                try:
                    info = entry.stat(follow_symlinks=False)
                    folder = stat.S_ISDIR(info.st_mode)
                    if not folder and not stat.S_ISREG(info.st_mode):
                        continue
                    if info.st_dev != device or (folder and (parent / entry.name in boundaries or depth >= 160)):
                        skipped += 1
                        continue
                    if not folder and info.st_nlink > 1:
                        if info.st_ino in hardlinks:
                            continue
                        hardlinks.add(info.st_ino)
                    size = info.st_blocks*512
                    children = []
                    if folder:
                        child = os.open(entry.name, flags, dir_fd=fd)
                        try:
                            files, children = walk(child, parent / entry.name, depth+1)
                            size += files
                        finally:
                            os.close(child)
                    subtotal += size
                    if keep and size > 0:
                        count += 1
                        item = (size, entry.name, folder, children)
                        if len(biggest) < keep:
                            heapq.heappush(biggest, item)
                        else:
                            heapq.heappushpop(biggest, item)
                except OSError:
                    skipped += 1
        rows = []
        for size, name, folder, children in sorted(biggest, reverse=True):
            item = dict(name=os.fsencode(name).decode(errors="replace"), bytes=size,
                        url=(parent / name).as_uri() if folder else "")
            if children:
                item["children"] = children
            rows.append(item)
        if len(rows) < count:
            rows.append({"name": "", "bytes": subtotal-sum(r["bytes"] for r in rows), "url": ""})
        return subtotal, rows

    base = os.open(root, flags)
    try:
        total, entries = walk(base, root, 0)
    finally:
        os.close(base)
    return {"path": str(root), "url": root.as_uri(), "up": root.parent.as_uri() if root != root.parent else "",
            "entries": entries, "bytes": total, "skipped": skipped}


def main():
    if sys.argv[1:] == ["monitor"]:
        # Control owns stdin and stops the worker when its page is hidden.
        previous = {}
        for line in sys.stdin:
            output, previous = snapshot(previous)
            print(json.dumps(output), flush=True)
    elif len(sys.argv) == 3 and sys.argv[1] == "disk":
        try:
            os.nice(10)
            print(json.dumps(disk_usage(local_path(sys.argv[2]), tree=True)))
        except (OSError, ValueError, RecursionError):
            print('{"error":"disk"}')
    else:
        raise SystemExit(2)


if __name__ == "__main__":
    main()
