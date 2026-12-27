"""Measure a private offscreen Quickshell instance without touching a live profile.

Two sets of desktop widgets and bars share the one simulated Qt screen. All
external services are stubs. Run the same script against both source trees.
"""
import argparse
import json
from pathlib import Path
import re
import resource
import shutil
from statistics import median
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PANEL = """import QtQuick
import Quickshell
FloatingWindow {
    property bool focusable
    property int exclusiveZone
    property int exclusionMode
    component Sides: QtObject {
        property bool top
        property bool bottom
        property bool left
        property bool right
    }
    component Edges: QtObject {
        property int top
        property int bottom
        property int left
        property int right
    }
    property Sides anchors: Sides {}
    property Edges margins: Edges {}
}
"""
MEASURE = r"""
    ProcessMemory { id: memory }
    Timer {
        interval: 1000
        running: true
        onTriggered: {
            const match = memory.text().match(/^Pss:\s+(\d+)/m)
            console.log("Revelation-PSS", match ? match[1] : "unavailable")
            Qt.quit()
        }
    }
"""


def stub(path, body="exit 0"):
    path.write_text("#!/bin/sh\n" + body + "\n")
    path.chmod(0o700)


def stage(home, source=ROOT, control=False, settings=None, count=250):
    """Copy QML and JS only. Do not expose the real PATH, bus or compositor."""
    cmd = home / "bin"
    cmd.mkdir()
    apps = home / "data/applications"
    apps.mkdir(parents=True)
    for i in range(count):
        (apps / f"app-{i}.desktop").write_text(
            f"[Desktop Entry]\nName=Application {i:04d}\nGenericName=Example App {i}\n"
            f"Type=Application\nExec=/bin/true\nComment=Example {i}\n")
    for name in ("qs", "mmsg", "bash", "sh", "python3", "hyprctl", "wl-paste", "df",
                 "notify-send", "wlr-randr", "cava", "ping", "pw-dump"):
        stub(cmd / name)
    stub(cmd / "control", """echo '{"active":"","targets":{}}'""")
    env = dict(HOME=str(home), XDG_DATA_HOME=str(home / "data"), XDG_DATA_DIRS=str(home / "share"),
               XDG_CONFIG_HOME=str(home), XDG_RUNTIME_DIR=str(home), XDG_CACHE_HOME=str(home / "cache"),
               XDG_STATE_HOME=str(home / "state"), LANG="C.UTF-8", PATH=str(cmd),
               DBUS_SESSION_BUS_ADDRESS=f"unix:path={home}/stub", DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/stub",
               QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", QT_FORCE_STDERR_LOGGING="1",
               KIROSHI_CONTROL_BIN=str(cmd / "control"), MANGO_INSTANCE_SIGNATURE="test")
    (home / "kiroshi-control.json").write_text(json.dumps({"asciiBoot": False, **(settings or {})}))
    profile = home / "app"
    profile.mkdir()
    control_files = {"WidgetPrefs.qml", "AsciiArt.js", "AsciiCanvas.qml", "WallpaperPreview.qml", "SettingsIndex.js"}
    for folder in (["control"] if control else ["base", "quickshell", "control"]):
        for path in (source / folder).iterdir():
            if path.suffix not in (".qml", ".js"):
                continue
            if folder == "control" and not control and path.name not in control_files:
                continue
            text = path.read_text()
            if "PanelWindow {" in text:
                text = "\n".join(line for line in text.splitlines() if "WlrLayershell." not in line)
                text = text.replace("PanelWindow {", "TestPanel {")
            (profile / path.name).write_text(text)
    (profile / "TestPanel.qml").write_text(PANEL)
    for key in ("tags", "layout", "telemetry", "audio", "wallpaper-list", "palette", "calc"):
        stub(profile / ("kiroshi-" + key))
    entry = profile / "shell.qml"
    if not control:
        source_text = entry.read_text()
        if "import QtQuick\n" not in source_text:
            source_text = source_text.replace("import Quickshell", "import QtQuick\nimport Quickshell", 1)
        entry.write_text(source_text.replace("delegate: Bar {}", "delegate: Bar { implicitWidth: 1440 }"))
    return env, entry


def run_scene(env, entry, timeout=12):
    qs = shutil.which("qs")
    if not qs:
        raise RuntimeError("Не найден Quickshell (qs)")
    result = subprocess.run([qs, "--path", entry], env=env, timeout=timeout, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
    if result.returncode or re.search(r"ERROR qml|WARN scene|Binding loop|ReferenceError|TypeError|SyntaxError", log):
        raise RuntimeError(log[-4000:])
    return log


def measure(source, profile, count):
    with tempfile.TemporaryDirectory(prefix="revelation-bench-") as tmp:
        control = profile == "Control"
        env, entry = stage(Path(tmp), source, control, {"minimalBar": profile == "Minimal"}, count)
        (entry.parent / "ProcessMemory.qml").write_text(
            'import Quickshell.Io\nFileView { path: "/proc/self/smaps_rollup"; preload: false; blockAllReads: true }\n')
        text = entry.read_text()
        if not control:
            # Duplicate the actual models, including their visibility gates.
            start = text.index("    Variants {")
            end = text.index("    Launcher {}", start)
            outputs = text[start:end]
            if "delegate: Bar {" not in outputs or "delegate: DesktopWidgets {" not in outputs:
                raise RuntimeError("Не найдены модели бара и рабочего стола")
            text = text[:end] + outputs + text[end:]
        entry.write_text(text.rsplit("}", 1)[0] + MEASURE + "}\n")
        before = resource.getrusage(resource.RUSAGE_CHILDREN)
        log = run_scene(env, entry)
        after = resource.getrusage(resource.RUSAGE_CHILDREN)
        pss = re.search(r"Revelation-PSS (\d+)", log)
        if not pss:
            raise RuntimeError(log[-1000:])
        cpu = after.ru_utime + after.ru_stime - before.ru_utime - before.ru_stime
        return int(pss[1]) / 1024, 1000 * cpu


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT)
    parser.add_argument("--before", type=Path, help="Вторая локальная версия для сравнения")
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--apps", type=int, default=250)
    args = parser.parse_args()
    if args.runs < 1 or args.apps < 0:
        parser.error("Нужно хотя бы одно измерение и неотрицательное число приложений")
    roots = [("текущая", args.source)] if args.before is None else [("до", args.before), ("после", args.source)]
    print(f"Qt offscreen · приложений {args.apps} · запусков на профиль {args.runs}")
    print("PSS процесса через 1 с после старта таймера. Время ЦП включает запуск, работу и выход.")
    for profile in ("Shell", "Minimal", "Control"):
        samples = {key: [] for key, _ in roots}
        for iteration in range(args.runs):
            for key, source in (roots if iteration % 2 == 0 else reversed(roots)):
                samples[key].append(measure(source, profile, args.apps))
        for key, rows in samples.items():
            pss, cpu = map(median, zip(*rows))
            print(f"{profile:8} {key:6} PSS {pss:6.1f} МиБ   ЦП {cpu:6.1f} мс", flush=True)


if __name__ == "__main__":
    main()
