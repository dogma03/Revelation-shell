"""Build one runnable archive containing the control panel, shell and native helpers."""
import hashlib
from pathlib import Path
import platform
import tarfile
import tempfile
import os

import subprocess

PROJECT = Path(__file__).resolve().parents[1]
BINS = ["kiroshi-" + name for name in ("audio", "calc", "clip-entry", "control", "layout", "palette", "tags", "telemetry", "tray-close", "wallpaper-list")]


def main():
    compiled = PROJECT / "target/release"
    cmd = ["cargo", "build", "--offline", "--release", "--target-dir", str(compiled.parent)]
    for name in BINS:
        cmd.extend(["--bin", name])
    subprocess.run(cmd, cwd=PROJECT, check=True)
    output = PROJECT / "target/kiroshi-control.run"
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        payload = Path(tmp) / "control.tar.gz"
        with tarfile.open(payload, "w:gz") as archive:
            for name in ("kiroshi-control", "Makefile", "base", "quickshell", "lock",
                         "control/desktop_archive.py", "control/DesktopArchive.qml",
                         "control/guard.py", "control/SettingsGuard.qml",
                         "control/PageField.qml", "control/ClearLog.qml", "control/SettingsPage.qml",
                         "control/WidgetsPage.qml", "control/AppearancePage.qml", "control/ShellPage.qml",
                         "control/PowerPage.qml", "control/ExternalMonitor.qml", "control/ddc.py",
                         "control/DiagnosticsPage.qml", "control/BarPage.qml",
                         "control/AsciiPage.qml", "control/ToolsPage.qml",
                         "control/CaptionSettings.qml", "control/captions.py", "control/caption-setup.py",
                         "control/SystemPage.qml", "control/PageLabel.qml", "control/PageChoice.qml", "control/ShellQuery.qml",
                         "control/SessionEditor.qml", "control/KeyboardMap.qml", "control/KeyboardLighting.qml", "control/TouchpadSettings.qml", "control/session.py",
                         "control/BootReport.qml", "control/boot.py", "control/BackgroundApps.qml", "control/background.py",
                         "control/Temperatures.qml", "control/PowerTest.qml", "control/Wakeups.qml", "control/wakeups.py",
                         "control/OptionCheck.qml", "control/PanelCatalog.js", "control/PanelDesigner.qml",
                         "control/ArtSettings.qml", "control/MachineMark.qml", "control/PhotoScene.qml", "control/saver-photo.py",
                         "control/MouseCharge.qml", "control/MouseBatteryLabel.qml", "control/vxe.py", "control/MemoryGrowth.qml", "control/Orphans.qml",
                         "control/MaintenanceJob.qml", "control/DiskHealth.qml", "control/maintenance.py",
                         "control/PageAction.qml", "control/resources.py", "control/ResourcesPage.qml", "control/ResourceMap.js",
                         "control/SettingsIndex.js", "control/StallList.qml", "control/ControlPalette.qml", "control/FrameMark.qml", "control/PanelPreview.qml", "control/PanelEntrance.qml", "control/AsciiReveal.qml",
                         "control/AsciiArt.js", "control/AsciiCanvas.qml", "control/WalPalette.qml", "control/brightness-keys.py",
                         "control/backup.py", "control/shell.qml", "control/WallpaperPreview.qml", "control/WidgetPrefs.qml", "control/ActiveOutput.qml", "control/BarPreview.qml", "control/WidgetPreview.qml", "control/kiroshi-control.svg"):
                archive.add(PROJECT / name, arcname=name)
            for name in BINS:
                archive.add(compiled / name, arcname="bin/" + name)
        data = payload.read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        header = f"""#!/bin/sh
set -eu
[ "$(uname -m)" = "{platform.machine()}" ] || {{ echo "Требуется {platform.machine()}" >&2; exit 1; }}
root="${{XDG_DATA_HOME:-$HOME/.local/share}}/kiroshi-control"
dir="$root/{digest}"
mkdir -p "$root"
if [ ! -x "$dir/kiroshi-control" ]; then
    work=$(mktemp -d "$root/.extract.XXXXXXXX")
    trap 'rm -rf -- "$work"' EXIT
    tail -n +PAYLOAD_LINE "$0" > "$work/archive"
    (cd "$work" && echo "{digest}  archive" | sha256sum -c --status)
    mkdir "$work/app"
    tar -xzf "$work/archive" -C "$work/app"
    mv -T "$work/app" "$dir" || test -x "$dir/kiroshi-control"
    rm -rf -- "$work"
    trap - EXIT
fi
exec "$dir/kiroshi-control" "$@"
exit 1
"""
        # tail uses one-based line numbers.
        header = header.replace("PAYLOAD_LINE", str(header.count("\n") + 1))
        ready = Path(tmp) / "control.run"
        ready.write_bytes(header.encode() + data)
        ready.chmod(0o755)
        os.replace(ready, output)
    print(output)


if __name__ == "__main__":
    main()
