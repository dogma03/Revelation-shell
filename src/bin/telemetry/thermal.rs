//! One hwmon reading per active device. Do not start utilities or wake a
//! suspended GPU just to populate a chart.
use kiroshi_calc::quote_json;
use std::{fs, path::Path};

fn text(path: &Path) -> String {
    fs::read_to_string(path)
        .unwrap_or_default()
        .trim()
        .to_owned()
}

fn solid_state(device: &Path) -> bool {
    fs::read_dir(device.join("block"))
        .into_iter()
        .flatten()
        .flatten()
        .any(|entry| text(&entry.path().join("queue/rotational")) == "0")
}

fn reading(dir: &Path) -> Option<String> {
    let driver = text(&dir.join("name"));
    let device = dir.join("device");
    let kind = match driver.as_str() {
        "nvme" => "ssd",
        "drivetemp" if solid_state(&device) => "ssd",
        "amdgpu" | "radeon" | "nouveau" | "nvidia" | "i915" | "xe" | "gpu_thermal" => "gpu",
        _ => return None,
    };
    if matches!(
        text(&device.join("power/runtime_status")).as_str(),
        "suspended" | "suspending"
    ) {
        return None;
    }
    let mut inputs = Vec::new();
    for entry in fs::read_dir(dir).ok()?.flatten() {
        let path = entry.path();
        let name = path.file_name()?.to_str()?;
        let Some(stem) = name.strip_suffix("_input") else {
            continue;
        };
        let Some(index) = stem
            .strip_prefix("temp")
            .and_then(|v| v.parse::<u16>().ok())
        else {
            continue;
        };
        let label = text(&dir.join(format!("{stem}_label")));
        let score = match label.to_ascii_lowercase().as_str() {
            "composite" | "edge" | "gpu" | "core" | "gpu core" => 0,
            "" => 1,
            "junction" | "hotspot" | "hot spot" => 2,
            "mem" | "memory" | "vram" => continue,
            _ => 3,
        };
        inputs.push((score, index, label, path));
    }
    inputs.sort();
    for (_, index, label, path) in inputs {
        if text(&dir.join(format!("temp{index}_fault"))) == "1" {
            continue;
        }
        let Ok(raw) = text(&path).parse::<i32>() else {
            continue;
        };
        if !(-40000..=150000).contains(&raw) {
            continue;
        }
        let c = (raw as f64 / 1000.0).round() as i32;
        let hw = dir.file_name()?.to_str()?;
        let dev = device
            .canonicalize()
            .ok()
            .and_then(|p| p.file_name()?.to_str().map(str::to_owned))
            .filter(|name| name != "device")
            .unwrap_or_else(|| hw.to_owned());
        let id = format!("{driver}/{dev}/{hw}/{index}");
        let mut title = format!("{driver} · {dev}");
        if !label.is_empty() {
            title.push_str(" · ");
            title.extend(label.chars().take(40));
        }
        return Some(format!(
            r#"{{"id":{},"kind":"{kind}","label":{},"c":{c}}}"#,
            quote_json(&id),
            quote_json(&title)
        ));
    }
    None
}

pub fn snapshot(root: &Path) -> String {
    let mut values: Vec<_> = fs::read_dir(root)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|entry| reading(&entry.path()))
        .collect();
    values.sort();
    values.truncate(32);
    format!("[{}]", values.join(","))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn chooses_composite_and_edge_and_skips_sleeping_devices() {
        let root = std::env::temp_dir().join(format!("revelation-heat-{}", std::process::id()));
        assert_eq!(snapshot(&root), "[]");
        let put = |name: &str, value: &str| {
            let file = root.join(name);
            fs::create_dir_all(file.parent().unwrap()).unwrap();
            fs::write(file, value).unwrap();
        };
        for (dir, driver) in [
            ("a", "nvme"),
            ("b", "amdgpu"),
            ("c", "coretemp"),
            ("d", "drivetemp"),
            ("e", "nouveau"),
        ] {
            put(&format!("{dir}/name"), driver);
            put(&format!("{dir}/temp1_input"), "91500");
        }
        put("d/device/block/sda/queue/rotational", "1");
        put("e/device/power/runtime_status", "suspended");
        put("a/temp2_label", "Composite\n");
        put("a/temp2_input", "49300");
        put("b/temp1_label", "junction");
        put("b/temp2_label", "edge");
        put("b/temp2_input", "55500");
        let sample = snapshot(&root);
        assert_eq!(sample.matches("\"kind\"").count(), 2);
        assert!(sample.contains("\"c\":49") && sample.contains("\"c\":56"));
        put("a/temp1_input", "-273150");
        put("a/temp2_fault", "1");
        put("b/temp2_input", "bad");
        put("d/device/block/sda/queue/rotational", "0\n");
        let sample = snapshot(&root);
        assert!(!sample.contains("nvme"));
        assert!(sample.contains("drivetemp") && sample.contains("junction"));
        assert_eq!(sample.matches("\"c\":92").count(), 2);
        fs::remove_dir_all(root).unwrap();
    }
}
