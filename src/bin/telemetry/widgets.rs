use kiroshi_calc::quote_json;
use std::{
    collections::BTreeMap,
    fs,
    path::{Path, PathBuf},
    time::{Duration, Instant},
};

type Devices = BTreeMap<String, [u64; 2]>;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Metrics {
    pub packets: bool,
    net: bool,
    disk: bool,
    temps: bool,
    route: bool,
}

impl Metrics {
    pub fn standard() -> Self {
        Self {
            packets: true,
            ..Self::default()
        }
    }

    // Preserve the original commands for non-QML clients and older shells.
    // "sample basic" only includes the fixed telemetry frame. Optional
    // counters use independent flags so a single sensor cannot wake them all.
    pub fn parse(line: &str) -> Option<Self> {
        match line {
            "sample" => Some(Self::standard()),
            "sample widgets" | "sample widgets route" => Some(Self {
                packets: true,
                net: true,
                disk: true,
                temps: true,
                route: line.ends_with(" route"),
            }),
            _ => {
                let mut fields = line.split_whitespace();
                if fields.next() != Some("sample") || fields.next() != Some("basic") {
                    return None;
                }
                let mut metrics = Self::default();
                for flag in fields {
                    match flag {
                        "packets" => metrics.packets = true,
                        "net" => metrics.net = true,
                        "disk" => metrics.disk = true,
                        "temps" => metrics.temps = true,
                        "route" => metrics.route = true,
                        _ => return None,
                    }
                }
                Some(metrics)
            }
        }
    }
}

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

fn sensors(hwmon: &Path) -> Vec<(PathBuf, String)> {
    let mut rows = BTreeMap::new();
    for chip in hwmon.read_dir().into_iter().flatten().flatten() {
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
            let label = fs::read_to_string(root.join(format!("{id}_label")))
                .unwrap_or_else(|_| id.to_owned());
            rows.insert(
                (chip.file_name(), id.to_owned()),
                (file.path(), quote_json(label.trim())),
            );
        }
    }
    rows.into_values().collect()
}

// Routing tables only. Connectivity itself comes from NetworkManager.
fn route(v4: &str, v6: &str) -> Option<(String, String)> {
    let ipv4 = v4
        .lines()
        .filter_map(|line| {
            let f: Vec<_> = line.split_whitespace().collect();
            if f.len() < 8
                || f[0] == "lo"
                || f[1] != "00000000"
                || f[7] != "00000000"
                || u32::from_str_radix(f[3], 16).ok()? & 0x201 != 1
            {
                return None;
            }
            let address =
                std::net::Ipv4Addr::from(u32::from_str_radix(f[2], 16).ok()?.to_ne_bytes());
            Some((
                f[6].parse::<u32>().ok()?,
                f[0],
                if address.is_unspecified() {
                    String::new()
                } else {
                    address.to_string()
                },
            ))
        })
        .min_by_key(|r| r.0);
    let ipv6 = || {
        v6.lines()
            .filter_map(|line| {
                let f: Vec<_> = line.split_whitespace().collect();
                if f.len() < 10
                    || f[9] == "lo"
                    || f[1] != "00"
                    || u128::from_str_radix(f[0], 16).ok()? != 0
                    || u32::from_str_radix(f[8], 16).ok()? & 0x201 != 1
                {
                    return None;
                }
                let address = std::net::Ipv6Addr::from(u128::from_str_radix(f[4], 16).ok()?);
                Some((
                    u32::from_str_radix(f[5], 16).ok()?,
                    f[9],
                    if address.is_unspecified() {
                        String::new()
                    } else {
                        address.to_string()
                    },
                ))
            })
            .min_by_key(|r| r.0)
    };
    ipv4.or_else(ipv6)
        .map(|(_, device, gateway)| (device.to_owned(), gateway))
}

fn topology() -> String {
    let ipv4 = fs::read_to_string("/proc/net/route").unwrap_or_default();
    let ipv6 = fs::read_to_string("/proc/net/ipv6_route").unwrap_or_default();
    match route(&ipv4, &ipv6) {
        Some((device, gateway)) => format!("[{},{}]", quote_json(&device), quote_json(&gateway)),
        None => "null".into(),
    }
}

#[derive(Default)]
pub struct Sampler {
    previous: Option<(Instant, Option<Devices>, Option<Devices>)>,
    sensors: Vec<(PathBuf, String)>,
    scanned: Option<Instant>,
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
    fn temperatures(&mut self, hwmon: &Path, now: Instant) -> Vec<String> {
        // Sensor names rarely change. Cache identification only, never values.
        if self
            .scanned
            .is_none_or(|last| now.duration_since(last) >= Duration::from_secs(60))
        {
            self.sensors = sensors(hwmon);
            self.scanned = Some(now);
        }
        let mut rows = Vec::with_capacity(self.sensors.len());
        for (file, label) in &self.sensors {
            match fs::read_to_string(file) {
                Ok(input) => {
                    if let Ok(value) = input.trim().parse::<i32>() {
                        rows.push(format!("[{},{}]", label, value / 1000));
                    }
                }
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => self.scanned = None,
                Err(_) => {}
            }
        }
        rows
    }

    pub fn sample(&mut self, metrics: Metrics) -> Option<String> {
        if !metrics.net && !metrics.disk && !metrics.temps && !metrics.route {
            self.previous = None;
            return None;
        }
        let time = Instant::now();
        let net = metrics.net.then(network).flatten();
        let disk = metrics.disk.then(disks).flatten();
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
        let route = if metrics.route {
            topology()
        } else {
            "null".into()
        };
        let temps = if metrics.temps {
            self.temperatures(Path::new("/sys/class/hwmon"), time)
                .join(",")
        } else {
            String::new()
        };
        Some(format!(
            r#"{{"net":{},"disk":{},"route":{},"temps":[{}]}}"#,
            output[0], output[1], route, temps
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn selected_sources_and_legacy_protocol() {
        assert_eq!(Metrics::parse("sample basic"), Some(Metrics::default()));
        assert_eq!(
            Metrics::parse("sample"),
            Metrics::parse("sample basic packets")
        );
        assert_eq!(
            Metrics::parse("sample widgets"),
            Metrics::parse("sample basic disk net temps packets")
        );
        assert_eq!(
            Metrics::parse("sample widgets route"),
            Metrics::parse("sample basic route disk net temps packets")
        );
        assert_eq!(
            Metrics::parse("sample basic net"),
            Some(Metrics {
                net: true,
                ..Default::default()
            })
        );
        assert!(Metrics::parse("sample basic nope").is_none());
        assert!(Metrics::parse("sample widgets net").is_none());
        let mut s = Sampler {
            previous: Some((Instant::now(), Some(Devices::new()), None)),
            ..Default::default()
        };
        assert_eq!(s.sample(Metrics::default()), None);
        assert!(s.previous.is_none() && s.scanned.is_none());
        let old = Some(Devices::from([("sda".into(), [112, 12])]));
        let new = Some(Devices::from([("sda".into(), [120, 10])]));
        assert_eq!(rates(&new, &old, 2.0), Some([4, 0]));
        assert_eq!(rates(&new, &None, 2.0), None);
        assert_eq!(rates(&new, &old, 0.0), None);
    }

    #[test]
    fn cache_labels_but_read_live_values_and_rediscover_devices() {
        let path = std::env::temp_dir().join(format!("revelation-hwmon-{}", std::process::id()));
        let chip = path.join("hwmon2");
        fs::create_dir_all(&chip).unwrap();
        fs::write(chip.join("name"), "k10temp\n").unwrap();
        fs::write(chip.join("temp1_label"), "Tctl\n").unwrap();
        let input = chip.join("temp1_input");
        fs::write(&input, "42000").unwrap();
        let now = Instant::now();
        let mut s = Sampler::default();
        assert_eq!(s.temperatures(&path, now), [r#"["Tctl",42]"#]);
        fs::write(&input, "51999").unwrap();
        fs::write(chip.join("temp1_label"), "Tdie").unwrap();
        assert_eq!(s.temperatures(&path, now), [r#"["Tctl",51]"#]);
        assert_eq!(
            s.temperatures(&path, now + Duration::from_secs(61)),
            [r#"["Tdie",51]"#]
        );
        fs::remove_file(&input).unwrap();
        assert!(s
            .temperatures(&path, now + Duration::from_secs(62))
            .is_empty());
        assert!(s.scanned.is_none());
        fs::remove_dir_all(path).unwrap();
    }

    #[test]
    fn local_route_selection() {
        let routes = "wlan0 00000000 0101000A 0003 0 0 600 00000000\n\
                      tun0 00000000 00000000 0000 0 0 5 00000000\n\
                      eth0 00000000 0101A8C0 0003 0 0 100 00000000";
        assert_eq!(
            route(routes, ""),
            Some(("eth0".into(), "192.168.1.1".into()))
        );
        assert_eq!(route("", ""), None);
        let v6 = "00000000000000000000000000000000 00 0 0 fe800000000000000000000000000001 00000010 0 0 00000003 eth0";
        assert_eq!(route("", v6), Some(("eth0".into(), "fe80::1".into())));
    }
}
