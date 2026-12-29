// User-level installation and process entry point for the Control UI.
#[path = "control/power.rs"]
mod power;
#[path = "control/diagnostics.rs"]
mod diagnostics;

use std::{
    env, fs,
    fs::{File, OpenOptions},
    io::{self, Write},
    os::unix::process::CommandExt,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

const HELPERS: &[&str] = &[
    "audio",
    "calc",
    "clip-entry",
    "layout",
    "palette",
    "tags",
    "telemetry",
    "tray-close",
    "wallpaper-list",
];
const CONFIG_FILES: &[&str] = &[
    "Ui.qml",
    "Panels.qml",
    "PowerContent.qml",
    "CalendarContent.qml",
    "WifiContent.qml",
    "BtContent.qml",
    "NotifyContent.qml",
    "Bar.qml",
    "Launcher.qml",
    "Wallpaper.qml",
    "WallpaperContent.qml",
    "Telemetry.qml",
    "Theme.qml",
    "SysContent.qml",
    "Toasts.qml",
    "Notif.qml",
    "shell.qml",
];
const WIDGETS: &[&str] = &[
    "AsciiArt.js",
    "AsciiBacklight.qml",
    "AsciiBattery.qml",
    "AsciiBoot.qml",
    "AsciiBootCard.qml",
    "AsciiCanvas.qml",
    "AsciiCard.qml",
    "AsciiCover.qml",
    "AsciiDecode.qml",
    "AsciiFrame.qml",
    "AsciiGauge.qml",
    "AsciiOsd.qml",
    "AsciiPower.qml",
    "AsciiReveal.qml",
    "BatteryContent.qml",
    "BatteryGraph.qml",
    "QuickTimers.qml",
    "TimerUtils.js",
    "SettingsIndex.js",
    "TypingTools.qml",
    "ScreenLighting.qml",
    "RefreshPolicy.qml",
    "CaptureContent.qml",
    "CaptureModel.js",
    "CaptureFeed.qml",
    "BorderController.qml",
    "EdgeWave.qml",
    "FrameCorner.qml",
    "FrameMark.qml",
    "IdlePause.qml",
    "Lens.qml",
    "MangoFeed.qml",
    "LidSleep.qml",
    "MangoTags.qml",
    "MangoTagRow.qml",
    "WindowRouter.qml",
    "MonitorCard.qml",
    "OverviewGrid.qml",
    "PanelShade.qml",
    "ScannerCard.qml",
    "ScreenTool.qml",
    "ScrollStrip.qml",
    "ScreenshotEditor.qml",
    "SessionHistory.qml",
    "BarPointer.qml",
    "MachineMark.qml",
    "MouseCharge.qml",
    "MouseBatteryLabel.qml",
    "vxe.py",
    "Captions.qml",
    "CaptionOverlay.qml",
    "captions.py",
    "PanelStack.qml",
    "PanelCatalog.js",
    "DeviceHeat.qml",
    "PowerTrial.qml",
    "ToolBoard.qml",
    "ToolWindows.qml",
    "WallpaperField.qml",
    "WallpaperRhythm.qml",
    "WallpaperClock.qml",
    "WallpaperFrame.qml",
    "WindowOps.js",
    "DevicePolicy.js",
    "WindowProbe.qml",
    "PanelEntrance.qml",
    "MediaPanel.qml",
    "AppMixer.qml",
    "AudioPanel.qml",
    "Net.qml",
    "Bt.qml",
    "kiroshi-wallpaper-list",
    "kiroshi-palette",
    "kiroshi-audio",
    "PalettePicker.qml",
    "WallpaperComboBox.qml",
    "WallpaperFilter.qml",
    "WallpaperPreview.qml",
    "WalPalette.qml",
    "NotificationRules.qml",
    "TrayAction.qml",
    "WidgetPrefs.qml",
    "WidgetArt.js",
    "widget-spectrum.conf",
    "WidgetFeeds.qml",
    "DesktopCard.qml",
    "DesktopWidgets.qml",
    "kiroshi-telemetry",
    "kiroshi-tray-close",
    "kiroshi-clip-entry",
];

fn xdg(key: &str, fallback: &str) -> io::Result<PathBuf> {
    env::var_os(key)
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|p| PathBuf::from(p).join(fallback)))
        .ok_or_else(|| io::Error::other("HOME не задан"))
}

fn run(cmd: &mut Command) -> io::Result<()> {
    let status = cmd.status()?;
    if status.success() {
        Ok(())
    } else {
        Err(io::Error::other(format!("{cmd:?}: {status}")))
    }
}

struct Stage(PathBuf);
impl Stage {
    fn new(parent: &Path) -> io::Result<Self> {
        for suffix in 0..1000 {
            let path = parent.join(format!(".kiroshi-stage-{}-{suffix}", std::process::id()));
            match fs::create_dir(&path) {
                Ok(()) => return Ok(Self(path)),
                Err(e) if e.kind() == io::ErrorKind::AlreadyExists => (),
                Err(e) => return Err(e),
            }
        }
        Err(io::Error::other("Не удалось создать временный каталог"))
    }
}
impl Drop for Stage {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

fn copy(src: &Path, dst: &Path) -> io::Result<()> {
    fs::copy(src, dst)
        .map(|_| ())
        .map_err(|e| io::Error::new(e.kind(), format!("{}: {e}", src.display())))
}

fn copy_tree(src: &Path, dst: &Path) -> io::Result<()> {
    fs::create_dir_all(dst)?;
    for item in fs::read_dir(src)? {
        let item = item?;
        let target = dst.join(item.file_name());
        if item.file_type()?.is_dir() {
            copy_tree(&item.path(), &target)?;
        } else {
            copy(&item.path(), &target)?;
        }
    }
    Ok(())
}

fn helpers(root: &Path) -> io::Result<PathBuf> {
    let shipped = root.join("bin");
    if shipped.is_dir() {
        return Ok(shipped);
    }
    let target = root.join("target");
    let mut cargo = Command::new("cargo");
    cargo
        .current_dir(root)
        .args(["build", "--offline", "--release", "--target-dir"])
        .arg(&target);
    for bin in HELPERS {
        cargo.arg("--bin").arg(format!("kiroshi-{bin}"));
    }
    run(&mut cargo)?;
    Ok(target.join("release"))
}

fn locker(root: &Path, stage: &Path, layout: &Path, qml: &Path) -> io::Result<()> {
    fs::create_dir_all(stage)?;
    for item in fs::read_dir(root.join("lock"))? {
        let item = item?;
        let path = item.path();
        if matches!(
            path.extension().and_then(|s| s.to_str()),
            Some("qml" | "js")
        ) || item.file_name() == "lock"
        {
            copy(&path, &stage.join(item.file_name()))?;
        }
    }
    copy(
        &root.join("quickshell/WalPalette.qml"),
        &stage.join("WalPalette.qml"),
    )?;
    copy(
        &root.join("quickshell/WallpaperFrame.qml"),
        &stage.join("WallpaperFrame.qml"),
    )?;
    copy(layout, &stage.join("kiroshi-layout"))?;
    copy(
        &root.join("control/WidgetPrefs.qml"),
        &stage.join("WidgetPrefs.qml"),
    )?;
    copy(qml, &stage.join("KbLayout.qml"))
}

fn fresh(root: &Path, stage: &Path, dest: &Path) -> io::Result<()> {
    let bin = helpers(root)?;
    copy_tree(&root.join("base"), stage)?;
    for item in fs::read_dir(root.join("quickshell"))? {
        let item = item?;
        let name = item.file_name();
        let path = item.path();
        if path.extension().is_some_and(|s| s == "qml")
            || name == "WidgetArt.js"
            || matches!(
                name.to_str(),
                Some("WindowOps.js" | "TimerUtils.js" | "CaptureModel.js" | "DevicePolicy.js" | "PanelCatalog.js")
            )
            || name == "widget-spectrum.conf"
        {
            copy(&path, &stage.join(name))?;
        }
    }
    for name in ["apply-palette.sh", "wallpaper-render.sh"] {
        copy(
            &root.join("quickshell").join(name),
            &stage.join("scripts").join(name),
        )?;
    }
    for name in [
        "WidgetPrefs.qml",
        "vxe.py",
        "captions.py",
        "AsciiArt.js",
        "AsciiCanvas.qml",
        "WallpaperPreview.qml",
        "SettingsIndex.js",
    ] {
        copy(&root.join("control").join(name), &stage.join(name))?;
    }
    for bin_name in HELPERS {
        let name = format!("kiroshi-{bin_name}");
        copy(&bin.join(&name), &stage.join(&name))?;
    }
    locker(
        root,
        &stage.join("kiroshi-lock"),
        &stage.join("kiroshi-layout"),
        &stage.join("KbLayout.qml"),
    )?;
    fs::rename(stage, dest)
}

fn publish(src: &Path, dest: &Path) -> io::Result<()> {
    if dest.is_file()
        && fs::read(src)? == fs::read(dest)?
        && fs::metadata(src)?.permissions() == fs::metadata(dest)?.permissions()
    {
        return Ok(());
    }
    fs::rename(src, dest)
}

fn update(root: &Path, stage: &Path, dest: &Path) -> io::Result<()> {
    let mut profile = CONFIG_FILES.to_vec();
    for name in ["ActiveOutput.qml", "KbLayout.qml", "Volume.qml"] {
        if dest.join(name).is_file() { profile.push(name); }
    }
    for name in &profile {
        copy(&dest.join(name), &stage.join(name))?;
    }
    run(Command::new("make").current_dir(root)
        .arg("update-display-names").arg(format!("config_dir={}", stage.display())))?;
    // Legacy upgrades patch the original labels. Normalize the staged copy first.
    let apply_patch = |file: &str, reverse: bool| -> io::Result<()> {
        let mut patch = Command::new("patch");
        patch.current_dir(stage).args(["--batch", "--force", "-p2", "-i"]).arg(root.join("quickshell").join(file));
        if reverse { patch.arg("-R"); }
        run(&mut patch)
    };
    if fs::read_to_string(stage.join("Wallpaper.qml"))?.contains("property string selectedPreset:") {
        apply_patch("wallpaper-selection.patch", true)?;
    }
    if fs::read_to_string(stage.join("Telemetry.qml"))?.contains("property string backlightDevice:") {
        apply_patch("lean-shell.patch", true)?;
    }
    if fs::read_to_string(stage.join("Notif.qml"))?.contains("signal toastShown(") {
        apply_patch("live-effects.patch", true)?;
    }
    if fs::read_to_string(stage.join("Bar.qml"))?.contains("MouseBatteryLabel {") {
        apply_patch("mouse-icon.patch", true)?;
    }
    if fs::read_to_string(stage.join("Bar.qml"))?.contains("WidgetPrefs.barSlots.mouseBattery") {
        apply_patch("control-lab.patch", true)?;
    }
    if fs::read_to_string(stage.join("Bar.qml"))?.contains("id: pointerLayer") {
        apply_patch("system-center.patch", true)?;
    }
    if fs::read_to_string(stage.join("Telemetry.qml"))?.contains("property string sampleRequest:") {
        apply_patch("efficiency.patch", true)?;
    }
    if fs::read_to_string(stage.join("Telemetry.qml"))?.contains("property string panelAction:") {
        apply_patch("workstation.patch", true)?;
    }
    if fs::read_to_string(stage.join("Launcher.qml"))?.contains("QuickTimers.suggestions") {
        apply_patch("session-tools.patch", true)?;
    }
    if fs::read_to_string(stage.join("shell.qml"))?.contains("ToolWindows {}") {
        apply_patch("desktop-tools.patch", true)?;
    }
    if fs::read_to_string(stage.join("Panels.qml"))?.contains("sourceComponent: card.shownPanel") {
        apply_patch("panel-animations.patch", true)?;
    }
    if fs::read_to_string(stage.join("shell.qml"))?.contains("AsciiOsd {}") {
        apply_patch("ascii-interface.patch", true)?;
    }
    if fs::read_to_string(stage.join("Bar.qml"))?.contains("Wayland.IdleInhibitor {") {
        apply_patch("prevent-idle.patch", true)?;
    }
    if fs::read_to_string(stage.join("Theme.qml"))?.contains("mono: WidgetPrefs.interfaceFont") {
        apply_patch("interface-font.patch", true)?;
    }
    let bar = fs::read_to_string(stage.join("Bar.qml"))?;
    if bar.contains("exclusiveZone: expanded ? Theme.barHeight : 0") {
        apply_patch("reveal-reserve-space.patch", true)?;
    }
    if bar.contains("readonly property int edgeHeight:") {
        apply_patch("edge-reveal.patch", true)?;
    } else if bar.contains("id: slidingSurface") {
        apply_patch("auto-hide-bar.patch", true)?;
    }
    if bar.contains("Layout.column: WidgetPrefs.barSlots.updates") {
        apply_patch("conditional-bar.patch", true)?;
    }
    if bar.contains("id: modules") {
        apply_patch("modular-bar.patch", true)?;
    }
    if bar.contains("!WidgetPrefs.minimalBar && Theme.brand") {
        apply_patch("minimal-bar-indicators.patch", true)?;
    }
    if bar.contains("WidgetPrefs.minimalBar") {
        apply_patch("minimal-bar.patch", true)?;
    }
    let power = fs::read_to_string(stage.join("PowerContent.qml"))?;
    if power.contains("WidgetPrefs.label(\"область\", \"region\")") {
        apply_patch("interface-language-details.patch", true)?;
    }
    if power.contains("function toggleLanguage()") {
        run(Command::new("patch").current_dir(stage)
            .args(["--batch", "--forward", "-p2", "-i"])
            .arg(root.join("quickshell/power-menu-layout.patch")))?;
    }
    if power.contains("WidgetPrefs.label(\"СЕАНС // ПИТАНИЕ\"") {
        let file = stage.join("Bar.qml");
        let localized = fs::read_to_string(&file)?;
        let previous = r#"weekdayKanji(d) + "  " + date"#;
        if localized.contains(previous) {
            fs::write(file, localized.replace(previous, r#"weekdayKanji(d) + " " + date"#))?;
        }
        apply_patch("interface-language.patch", true)?;
    }
    let mut make = Command::new("make");
    make.current_dir(root)
        .arg("install-desktop-widgets")
        .arg(format!("config_dir={}", stage.display()));
    if root.join("bin").is_dir() {
        make.arg(format!(
            "telemetry_binary={}",
            root.join("bin/kiroshi-telemetry").display()
        ));
        make.arg(format!(
            "tray_close_binary={}",
            root.join("bin/kiroshi-tray-close").display()
        ));
    }
    if root.join("bin").is_dir() {
        make.arg(format!("clip_binary={}", root.join("bin/kiroshi-clip-entry").display()));
    }
    if root.join("bin").is_dir() {
        make.arg(format!("wall_list_binary={}", root.join("bin/kiroshi-wallpaper-list").display()));
    }
    run(&mut make)?;
    apply_patch("interface-language.patch", false)?;
    apply_patch("interface-language-details.patch", false)?;
    apply_patch("minimal-bar.patch", false)?;
    apply_patch("minimal-bar-indicators.patch", false)?;
    apply_patch("modular-bar.patch", false)?;
    apply_patch("conditional-bar.patch", false)?;
    apply_patch("edge-reveal.patch", false)?;
    if !fs::read_to_string(stage.join("Wallpaper.qml"))?.contains("property Timer rotationTimer:") {
        apply_patch("wallpaper-rotation.patch", false)?;
    }
    apply_patch("reveal-reserve-space.patch", false)?;
    apply_patch("interface-font.patch", false)?;
    apply_patch("prevent-idle.patch", false)?;
    apply_patch("ascii-interface.patch", false)?;
    apply_patch("panel-animations.patch", false)?;
    apply_patch("desktop-tools.patch", false)?;
    apply_patch("session-tools.patch", false)?;
    apply_patch("workstation.patch", false)?;
    apply_patch("efficiency.patch", false)?;
    apply_patch("system-center.patch", false)?;
    apply_patch("control-lab.patch", false)?;
    apply_patch("mouse-icon.patch", false)?;
    apply_patch("live-effects.patch", false)?;
    apply_patch("lean-shell.patch", false)?;
    apply_patch("wallpaper-selection.patch", false)?;
    let bin = helpers(root)?;
    copy(&bin.join("kiroshi-palette"), &stage.join("kiroshi-palette"))?;
    copy(&bin.join("kiroshi-audio"), &stage.join("kiroshi-audio"))?;
    copy(&root.join("quickshell/WalPalette.qml"), &stage.join("WalPalette.qml"))?;
    copy(&root.join("quickshell/WallpaperFilter.qml"), &stage.join("WallpaperFilter.qml"))?;
    copy(&root.join("quickshell/PalettePicker.qml"), &stage.join("PalettePicker.qml"))?;
    let installed_locker = dest.join("kiroshi-lock");
    let staged_locker = stage.join("kiroshi-lock");
    let has_lock = installed_locker.join("shell.qml").is_file();
    if has_lock {
        locker(
            root,
            &staged_locker,
            &bin.join("kiroshi-layout"),
            &stage.join("KbLayout.qml"),
        )?;
    }
    let scripts = stage.join("scripts");
    fs::create_dir_all(&scripts)?;
    let base_scripts = [
        "layout-fix.py",
        "workspace.py",
        "display-rate.py",
        "screen-tools.py",
        "keyboard-light.py",
        "tuf_lamp.py",
        "hi75.py",
        "keyboard_devices.py",
        "terminal.zsh",
        "terminal-notify.py",
        "window-stats.py",
        "ascii-boot.py",
        "ascii-weather.py",
        "wallpaper-ascii.py",
        "count-updates.sh",
        "custom-palettes.py",
        "swaybg-handoff.py",
        "mango-borders.py",
        "wallpaper-set.sh",
        "wallpaper-restore.sh",
    ];
    for name in base_scripts {
        copy(&root.join("base/scripts").join(name), &scripts.join(name))?;
    }
    copy(&root.join("quickshell/apply-palette.sh"), &scripts.join("apply-palette.sh"))?;
    copy(&root.join("quickshell/wallpaper-render.sh"), &scripts.join("wallpaper-render.sh"))?;
    for name in base_scripts.into_iter().chain(["apply-palette.sh", "wallpaper-render.sh"]) {
        publish(&scripts.join(name), &dest.join("scripts").join(name))?;
    }
    for name in WIDGETS.iter().chain(&profile) {
        publish(&stage.join(name), &dest.join(name))?;
    }
    if has_lock {
        for item in fs::read_dir(&staged_locker)? {
            let item = item?;
            if item.file_name() != "shell.qml" {
                publish(&item.path(), &installed_locker.join(item.file_name()))?;
            }
        }
        publish(
            &staged_locker.join("shell.qml"),
            &installed_locker.join("shell.qml"),
        )?;
    }
    Ok(())
}

fn desktop_entry(root: &Path) -> io::Result<()> {
    let dir = xdg("XDG_DATA_HOME", ".local/share")?.join("applications");
    fs::create_dir_all(&dir)?;
    let stage = Stage::new(&dir)?;
    let icons = xdg("XDG_DATA_HOME", ".local/share")?.join("icons/hicolor/scalable/apps");
    fs::create_dir_all(&icons)?;
    let icon_stage = Stage::new(&icons)?;
    let icon = "kiroshi-control.svg";
    copy(&root.join("control").join(icon), &icon_stage.0.join(icon))?;
    publish(&icon_stage.0.join(icon), &icons.join(icon))?;
    let exe = root.join("kiroshi-control");
    let quoted = exe
        .to_str()
        .ok_or_else(|| io::Error::other("Имя каталога не в UTF-8"))?
        .replace('\\', "\\\\")
        .replace('"', "\\\"")
        .replace('$', "\\$")
        .replace(char::from(96), "\\`")
        .replace('%', "%%")
        .replace('\\', "\\\\");
    fs::write(stage.0.join("entry"),format!("[Desktop Entry]\nType=Application\nName=Life Vision Revelation Control\nExec=\"{quoted}\"\nIcon=kiroshi-control\nCategories=Settings;\n"))?;
    fs::rename(stage.0.join("entry"), dir.join("kiroshi-control.desktop"))
}

fn install(root: &Path) -> io::Result<()> {
    let config = xdg("XDG_CONFIG_HOME", ".config")?;
    let parent = config.join("quickshell");
    fs::create_dir_all(&parent)?;
    let guard = OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(parent.join(".kiroshi-install.lock"))?;
    guard.lock()?;
    let dest = parent.join("kiroshi");
    let stage = Stage::new(&parent)?;
    if dest.join("shell.qml").is_file() {
        update(root, &stage.0, &dest)?;
    } else if !dest.exists() || fs::read_dir(&dest)?.next().is_none() {
        fresh(root, &stage.0.join("kiroshi"), &dest)?;
    } else {
        return Err(io::Error::other(format!(
            "В {} уже есть файлы, но отсутствует shell.qml",
            dest.display()
        )));
    }
    match File::create_new(config.join("kiroshi-control.json")) {
        Ok(mut file) => file.write_all(b"{}\n")?,
        Err(e) if e.kind() == io::ErrorKind::AlreadyExists => (),
        Err(e) => return Err(e),
    }
    desktop_entry(root)?;
    println!("{} · {}", ui_text("Готово", "Done"), dest.display());
    Ok(())
}

fn main() -> io::Result<()> {
    let root = PathBuf::from(
        env::var_os("KIROSHI_PROJECT")
            .ok_or_else(|| io::Error::other("Запустите kiroshi-control из каталога проекта"))?,
    );
    match env::args().nth(1).as_deref() {
        Some("diagnostics") => diagnostics::report(),
        Some("charge-set") => power::charge_set(
            &env::args().nth(2).unwrap_or_default(), &env::args().nth(3).unwrap_or_default()),
        Some("power-status") => {
            power::status();
            Ok(())
        }
        Some("power-boost") => power::boost(&env::args().nth(2).unwrap_or_default()),
        Some("power-mode") => power::select(&env::args().nth(2).unwrap_or_default()),
        Some("power-set") => power::apply(&env::args().nth(2).unwrap_or_default()),
        Some("install") => install(&root),
        None | Some("--section") => {
            let section = env::args().nth(2).unwrap_or_default();
            if section.len() > 48 || !section.bytes().all(|b| b.is_ascii_lowercase()) {
                return Err(io::Error::other("Invalid settings section"));
            }
            let request = if section.is_empty() {
                vec!["show"]
            } else {
                vec!["openSection", section.as_str()]
            };
            fs::create_dir_all(xdg("XDG_CONFIG_HOME", ".config")?)?;
            let qml = root.join("control/shell.qml");
            if Command::new("qs")
                .args(["ipc", "--path"])
                .arg(&qml)
                .args(["call", "kiroshi-control"])
                .args(request)
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()
                .is_ok_and(|status| status.success())
            {
                return Ok(());
            }
            Err(Command::new("qs")
                .arg("--path")
                .arg(qml)
                .env("KIROSHI_CONTROL_BIN", env::current_exe()?)
                .env("KIROSHI_SECTION", section)
                .exec())
        }
        _ => Err(io::Error::other("Неизвестная команда")),
    }
}


fn ui_text<'a>(ru: &'a str, en: &'a str) -> &'a str {
    if std::env::var("KIROSHI_LANGUAGE").as_deref() == Ok("en") { en } else { ru }
}
