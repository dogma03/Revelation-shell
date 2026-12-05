use kiroshi_calc::quote_json;
use std::{collections::BTreeMap, fs, path::Path, time::Instant};

type Devices = BTreeMap<String, [u64; 2]>;

fn network() -> Option<Devices> {
    let data = fs::read_to_string("/proc/net/dev").ok()?;
    let mut devices = Devices::new();
    for line in data.lines().skip(2) {
        let (name, counters) = line.rsplit_once(':')?;
        let name = name.trim();
        if name == "lo" {
            continue;
        }
        let mut values = counters.split_whitespace();
        devices.insert(
            name.to_owned(),
            [values.next()?.parse().ok()?, values.nth(7)?.parse().ok()?],
        );
    }
    Some(devices)
}

fn disks() -> Option<Devices> {
    let mut devices = Devices::new();
    for drive in fs::read_dir("/sys/block").ok()?.flatten() {
        // Count hardware disks once, excluding partitions and stacked virtual devices.
        if !drive.path().join("device").exists() {
            continue;
        }
        let Ok(stat) = fs::read_to_string(drive.path().join("stat")) else {
            continue;
        };
        let mut fields = stat.split_whitespace();
        let (read, written) = (
            fields.nth(2)?.parse::<u64>().ok()?,
            fields.nth(3)?.parse::<u64>().ok()?,
        );
        devices.insert(
            drive.file_name().to_string_lossy().into_owned(),
            [read * 512, written * 512],
        );
    }
    (!devices.is_empty()).then_some(devices)
}

fn temperatures() -> Vec<String> {
    let mut rows = BTreeMap::new();
    for chip in Path::new("/sys/class/hwmon")
        .read_dir()
        .into_iter()
        .flatten()
        .flatten()
    {
        let root = chip.path();
        let name = fs::read_to_string(root.join("name")).unwrap_or_default();
        if !matches!(
            name.trim(),
            "coretemp" | "k10temp" | "zenpower" | "cpu_thermal" | "cpu_thermal_zone"
        ) {
            continue;
        }
        for file in root.read_dir().into_iter().flatten().flatten() {
            let filename = file.file_name();
            let Some(id) = filename
                .to_str()
                .and_then(|s| s.strip_suffix("_input"))
                .filter(|s| s.starts_with("temp"))
            else {
                continue;
            };
            let Some(value) = fs::read_to_string(file.path())
                .ok()
                .and_then(|s| s.trim().parse::<i32>().ok())
            else {
                continue;
            };
            let label = fs::read_to_string(root.join(format!("{id}_label")))
                .unwrap_or_else(|_| id.to_owned());
            rows.insert(
                (chip.file_name(), id.to_owned()),
                format!("[{},{}]", quote_json(label.trim()), value / 1000),
            );
        }
    }
    rows.into_values().collect()
}

#[derive(Default)]
pub struct Sampler {
    previous: Option<(Instant, Option<Devices>, Option<Devices>)>,
}

fn rates(now: &Option<Devices>, prev: &Option<Devices>, seconds: f64) -> Option<[u64; 2]> {
    let mut totals = [0; 2];
    let (current, previous) = (now.as_ref()?, prev.as_ref()?);
    if seconds <= 0.0 {
        return None;
    }
    for (name, pair) in current {
        if let Some(old) = previous.get(name) {
            for i in 0..2 {
                totals[i] += pair[i].saturating_sub(old[i]);
            }
        }
    }
    Some(totals.map(|n| (n as f64 / seconds).round() as u64))
}
impl Sampler {
    pub fn sample(&mut self) -> String {
        let (time, net, disk) = (Instant::now(), network(), disks());
        let mut output = [String::from("null"), String::from("null")];
        if let Some((last, prev_net, prev_disk)) = &self.previous {
            let secs = time.duration_since(*last).as_secs_f64();
            for (i, pair) in [rates(&net, prev_net, secs), rates(&disk, prev_disk, secs)]
                .into_iter()
                .enumerate()
            {
                if let Some([a, b]) = pair {
                    output[i] = format!("[{a},{b}]");
                }
            }
        }
        self.previous = Some((time, net, disk));
        format!(
            r#"{{"net":{},"disk":{},"temps":[{}]}}"#,
            output[0],
            output[1],
            temperatures().join(",")
        )
    }
}
