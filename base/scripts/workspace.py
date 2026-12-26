"""Opt-in MangoWM workspace snapshot. Saved data never contains commands or titles."""
from collections import defaultdict
import configparser
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time


STATE = Path(os.getenv("XDG_STATE_HOME") or Path.home()/".local/state")/"kiroshi"/"workspace.json"
RUNTIME = Path(os.getenv("XDG_RUNTIME_DIR") or STATE.parent)
MARKER = RUNTIME/"revelation-workspace-session"
MONITOR = re.compile(r"[A-Za-z0-9_.-]{1,80}")
SKIP = {"quickshell", "qs", "org.quickshell", "kiroshi-control", "org.freedesktop.impl.portal.desktop.kde"}
LIMIT = 64


def atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as out:
        temp = Path(out.name)
        try:
            json.dump(data, out, ensure_ascii=False, allow_nan=False)
            out.flush()
            os.replace(temp,path)
        finally:
            temp.unlink(missing_ok=True)


def read(path):
    try:
        with path.open(encoding="utf-8") as f:
            value = f.read(131073)
            return json.loads(value) if len(value) <= 131072 else None
    except (OSError, ValueError):
        return None


def mango(*args):
    raw = subprocess.run(["mmsg", *args], check=True, timeout=2,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
    return json.loads(raw)


def objects(kind):
    data = mango("get","all-"+kind)
    rows = data if isinstance(data,list) else data.get(kind)
    if not isinstance(rows,list):
        raise ValueError(kind)
    return [row for row in rows if isinstance(row,dict)]


def appid(client):
    name = client.get("appid") or client.get("app_id")
    if not isinstance(name,str) or not name.isprintable() or len(name)>180:
        return ""
    return name.strip()


def eligible(c):
    return (type(c.get("id")) is int and c["id"] >= 0 and appid(c) and appid(c).lower() not in SKIP
            and not any(c.get(key) for key in ("is_swallowedby","is_scratchpad","is_namedscratchpad",
                                              "is_overlay","is_global","is_unmanaged_global")))


def tags(c):
    return sorted({i for i in c.get("tags",[]) if type(i) is int and 1<=i<=9})


def geometry(c):
    box = [c.get(key) for key in ("x","y","width","height")]
    if (all(type(v) is int and abs(v) <= 32768 for v in box) and min(box[2:]) >= 32):
        return box
    return None


def snapshot(clients, monitors):
    rows = []
    by_name = {m.get("name"):m for m in monitors}
    for c in sorted((c for c in clients if eligible(c)),key=lambda v:v["id"]):
        output = c.get("monitor","")
        if not isinstance(output,str) or not MONITOR.fullmatch(output) or not tags(c):
            continue
        item = dict(app=appid(c), output=output, tags=tags(c), floating=bool(c.get("is_floating")))
        rect = geometry(c)
        if item["floating"] and rect and not c.get("is_fullscreen"):
            monitor = by_name.get(output,{})
            x,y,w,h = rect
            item["box"] = [x-int(monitor.get("x",0)),y-int(monitor.get("y",0)),w,h]
        rows.append(item)
        if len(rows)==LIMIT:
            break
    return rows


def saved():
    rows = read(STATE)
    if not isinstance(rows,list) or len(rows)>LIMIT:
        return []
    for r in rows:
        if (not isinstance(r,dict) or not isinstance(r.get("app"),str) or not r["app"]
                or len(r["app"])>180 or r["app"].lower() in SKIP or not r["app"].isprintable()
                or not isinstance(r.get("output"),str) or not MONITOR.fullmatch(r["output"])
                or not isinstance(r.get("tags"),list) or not tags(r) or tags(r)!=r["tags"]
                or type(r.get("floating")) is not bool):
            return []
        box = r.get("box")
        if box is not None and (not isinstance(box,list) or len(box)!=4
                or not all(type(i) is int and abs(i)<=32768 for i in box) or min(box[2:])<32):
            return []
    return rows


def desktop_files():
    # Launch standard application entries only. Never replay /proc/cmdline,
    # document paths, shell commands, or an Exec string supplied by a snapshot.
    roots = [os.getenv("XDG_DATA_HOME") or Path.home()/".local/share"]
    roots.extend((os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"))
    ids,classes,seen = {},{},set()
    for root in roots:
        if not root or not Path(root).is_absolute():
            continue
        for path in sorted((Path(root)/"applications").glob("*.desktop")):
            key = path.stem.casefold()
            if key in seen or key in SKIP:
                continue
            seen.add(key)
            parser = configparser.ConfigParser(interpolation=None,strict=False)
            try:
                parser.read(path,encoding="utf-8")
                app = parser["Desktop Entry"]
                if (app.get("Type")!="Application" or app.getboolean("Hidden",False)
                        or app.getboolean("NoDisplay",False) or not app.get("Exec")):
                    continue
                ids[key] = path
                if app.get("StartupWMClass"):
                    classes.setdefault(app["StartupWMClass"].casefold(),path)
            except (OSError, KeyError, ValueError, configparser.Error):
                continue
    return {**classes,**ids}


def start(path):
    try:
        return subprocess.run(["gio","launch",str(path)], stdin=subprocess.DEVNULL,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                              timeout=4, start_new_session=True).returncode==0
    except (OSError,subprocess.SubprocessError):
        return False


def arrange(row, client, monitors):
    ident = client["id"]
    def send(action):
        reply = mango("dispatch",action,"client,"+str(ident))
        if reply.get("success") is not True:
            raise ValueError("dispatch")
    def current():
        data = mango("get","client",str(ident))
        c = data.get("client",data)
        if c.get("id",ident)!=ident or appid(c)!=row["app"]:
            raise ValueError("window disappeared")
        return c
    c = current()
    target = monitors.get(row["output"])
    tag = row["tags"][0]
    if target and c.get("monitor")!=row["output"]:
        send(f'tagcrossmon,{tag},{row["output"]}')
        c = current()
        if c.get("monitor") != row["output"]:
            return False
    if tags(c) != row["tags"]:
        if tags(c) != [tag]:
            send(f"tagsilent,{tag}")
        for extra in row["tags"][1:]:
            send(f"toggletag,{extra}")
        c = current()
    if not target or tags(c) != row["tags"]:
        return False
    # A dispatch can report success even when the client cannot be moved.
    # Respect minimized/fullscreen state instead of toggling it behind the user.
    if c.get("is_fullscreen") or c.get("is_minimized"):
        return bool(c.get("is_floating")) == row["floating"] and "box" not in row
    if bool(c.get("is_floating")) != row["floating"]:
        send("togglefloating")
        c = current()
    if bool(c.get("is_floating")) != row["floating"] or c.get("monitor") != row["output"]:
        return False
    if not row["floating"] or "box" not in row:
        return True
    if not geometry(c):
        return False
    x,y,w,h = row["box"]
    mw,mh = int(target.get("width") or 0),int(target.get("height") or 0)
    if mw and mh:
        w,h = min(w,mw),min(h,mh)
        x,y = max(0,min(x,mw-w)),max(0,min(y,mh-h))
    x += int(target.get("x",0))
    y += int(target.get("y",0))
    if (w,h)!=(c["width"],c["height"]):
        send(f'resizewin,{w-c["width"]:+d},{h-c["height"]:+d}')
        c = current()
    if (x,y)!=(c.get("x"),c.get("y")):
        send(f'movewin,{x-c["x"]:+d},{y-c["y"]:+d}')
        c = current()
    # A client can impose minimum sizes or the compositor can clamp the box.
    actual = geometry(c)
    return (actual is not None and c.get("monitor") == row["output"] and tags(c) == row["tags"]
            and all(abs(a-b) <= 2 for a,b in zip(actual,[x,y,w,h])))


def restore(rows):
    monitors = {m.get("name"):m for m in objects("monitors")}
    clients = [c for c in objects("clients") if eligible(c)]
    running = {appid(c) for c in clients}
    missing = list(dict.fromkeys(r["app"] for r in rows if r["app"] not in running))
    catalog = desktop_files() if missing else {}
    waiting,launched = set(),set()
    for key in missing:
        entry = catalog.get(key.casefold())
        if entry and entry not in launched and start(entry):
            launched.add(entry)
            waiting.add(key)
    # A single launch per app. Let browsers and editors restore their own windows.
    deadline = time.monotonic()+14
    while waiting and time.monotonic()<deadline:
        time.sleep(0.4)
        clients = [c for c in objects("clients") if eligible(c)]
        waiting -= {appid(c) for c in clients}
        if not waiting:
            time.sleep(0.35)
            clients = [c for c in objects("clients") if eligible(c)]
    available = defaultdict(list)
    for c in sorted(clients,key=lambda v:v["id"]):
        available[appid(c)].append(c)
    # Reserve exact matches first. With only one of two editor windows open,
    # an absent earlier row must not steal the one already on its saved tag.
    pairs = []
    pending = []
    for row in rows:
        group = available[row["app"]]
        exact = [c for c in group if c.get("monitor")==row["output"] and tags(c)==row["tags"]]
        if not exact:
            pending.append(row)
            continue
        candidate = min(exact, key=lambda c: bool(c.get("is_floating")) != row["floating"])
        group.remove(candidate)
        pairs.append((row,candidate))
    for row in pending:
        group = available[row["app"]]
        if group:
            pairs.append((row,group.pop(0)))
    placed = 0
    for row,candidate in pairs:
        try:
            placed += int(arrange(row,candidate,monitors))
        except (OSError,ValueError,KeyError,TypeError,subprocess.SubprocessError):
            continue
    return dict(status="restored",placed=placed,started=len(launched),count=len(rows))


def main(action):
    if action=="status":
        rows = saved()
        return dict(status="status",count=len(rows),apps=list(dict.fromkeys(r["app"] for r in rows)))
    if action=="clear":
        STATE.unlink(missing_ok=True)
        return dict(status="cleared")
    socket = os.environ.get("MANGO_INSTANCE_SIGNATURE")
    if not socket:
        return dict(status="no-mango")
    session = [socket,os.stat(socket).st_ino]
    if action=="save":
        rows = snapshot(objects("clients"),objects("monitors"))
        if not rows:
            return dict(status="empty")
        atomic(STATE,rows)
        atomic(MARKER,session)
        return dict(status="saved",count=len(rows))
    if action=="auto" and read(MARKER)==session:
        return dict(status="skipped")
    if action not in {"auto","restore"}:
        return dict(status="invalid")
    rows = saved()
    if not rows:
        return dict(status="empty")
    atomic(MARKER,session)
    return restore(rows)


if __name__=="__main__":
    try:
        RUNTIME.mkdir(parents=True,exist_ok=True,mode=0o700)
        with (RUNTIME/"revelation-workspace.lock").open("a") as guard:
            fcntl.flock(guard,fcntl.LOCK_EX|fcntl.LOCK_NB)
            result = main(sys.argv[1])
    except BlockingIOError:
        result = dict(status="busy")
    except (OSError, ValueError, AttributeError, KeyError, TypeError, IndexError, subprocess.SubprocessError):
        result = dict(status="failed")
    print(json.dumps(result,ensure_ascii=False))
