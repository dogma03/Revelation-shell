// ACPI platform profiles are provided by the firmware. Never synthesize unsupported choices.
use kiroshi_calc::quote_json;
use std::{
    fs,
    io::{self, Write},
    path::Path,
    process::{Command, Stdio},
};

const PROFILE: &str = "/sys/firmware/acpi/platform_profile";
const CHOICES: &str = "/sys/firmware/acpi/platform_profile_choices";

fn target<'a>(mode: &str, choices: &'a str) -> Option<&'a str> {
    let preferred: &[&str] = match mode {
        "eco" => &["low-power", "quiet", "cool"],
        "balanced" => &["balanced"],
        "performance" => &["performance", "balanced-performance"],
        _ => return None,
    };
    preferred
        .iter()
        .find_map(|value| choices.split_whitespace().find(|p| p == value))
}

const SUPPLIES: &str = "/sys/class/power_supply";
const END_THRESHOLD: &str = "charge_control_end_threshold";

fn battery_limits() -> Vec<(String, u8)> {
    let mut result = Vec::new();
    if let Ok(entries) = fs::read_dir(SUPPLIES) {
        for entry in entries.flatten() {
            let path = entry.path();
            if fs::read_to_string(path.join("type"))
                .unwrap_or_default()
                .trim()
                != "Battery"
            {
                continue;
            }
            if let Some(limit) = fs::read_to_string(path.join(END_THRESHOLD))
                .ok()
                .and_then(|s| s.trim().parse::<u8>().ok())
                .filter(|v| *v <= 100)
            {
                result.push((entry.file_name().to_string_lossy().into_owned(), limit));
            }
        }
    }
    result.sort();
    result
}

pub fn charge_set(name: &str, value: &str) -> io::Result<()> {
    if !matches!(value, "60" | "80" | "100") || !battery_limits().iter().any(|(id, _)| id == name) {
        return Err(io::Error::other("Батарея или порог недоступны"));
    }
    write_setting(&Path::new(SUPPLIES).join(name).join(END_THRESHOLD), value)
}

pub fn status() {
    let batteries = battery_limits()
        .into_iter()
        .map(|(name, limit)| format!("{{\"name\":{},\"limit\":{limit}}}", quote_json(&name)))
        .collect::<Vec<_>>()
        .join(",");
    let choices = fs::read_to_string(CHOICES).unwrap_or_default();
    let current = fs::read_to_string(PROFILE).unwrap_or_default();
    let mappings = ["eco", "balanced", "performance"]
        .iter()
        .filter_map(|key| {
            target(key, &choices).map(|v| format!("{}:{}", quote_json(key), quote_json(v)))
        })
        .collect::<Vec<_>>()
        .join(",");
    println!(
        "{{\"active\":{},\"targets\":{{{mappings}}},\"batteries\":[{batteries}]}}",
        quote_json(current.trim())
    );
}

pub fn apply(mode: &str) -> io::Result<()> {
    let choices = fs::read_to_string(CHOICES)?;
    let value = target(mode, &choices)
        .ok_or_else(|| io::Error::other("Этот режим недоступен на устройстве"))?;
    write_setting(Path::new(PROFILE), value)
}

fn write_setting(path: &Path, value: &str) -> io::Result<()> {
    if fs::read_to_string(path)?.trim() == value {
        return Ok(());
    }
    let data = format!("{value}\n");
    match fs::write(path, &data) {
        Err(e) if e.kind() == io::ErrorKind::PermissionDenied => {
            // Only the system tee runs with polkit authorization, never the user-installed app.
            let mut child = Command::new(Path::new("/usr/bin/pkexec"))
                .arg("/usr/bin/tee")
                .arg(path)
                .stdin(Stdio::piped())
                .stdout(Stdio::null())
                .spawn()?;
            let write_result = child.stdin.take().unwrap().write_all(data.as_bytes());
            if !child.wait()?.success() {
                return Err(io::Error::other(
                    "Настройка не применена. Проверьте авторизацию polkit.",
                ));
            }
            write_result?;
        }
        result => result?,
    }
    if fs::read_to_string(path)?.trim() != value {
        return Err(io::Error::other("Устройство не подтвердило новое значение"));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn supported_firmware_modes_only() {
        assert_eq!(target("eco", "quiet balanced performance"), Some("quiet"));
        assert_eq!(target("eco", "quiet low-power balanced"), Some("low-power"));
        assert_eq!(target("performance", "quiet balanced"), None);
        assert_eq!(target("custom", "custom performance"), None);
    }
}
