#[path = "telemetry/history.rs"]
mod history;
#[path = "telemetry/processes.rs"]
mod processes;
#[path = "telemetry/thermal.rs"]
mod thermal;
#[path = "telemetry/widgets.rs"]
mod widgets;
use std::{
    env, fs,
    io::{self, BufRead, BufReader, Write},
    path::Path,
    thread,
    time::{Duration, Instant},
};

// Only the first, aggregate line is needed. Avoid reading the per-core
// sections and the potentially very long interrupt counters on every tick.
fn system_ticks() -> io::Result<Option<(u64, u64)>> {
    let mut line = String::with_capacity(160);
    BufReader::with_capacity(256, fs::File::open("/proc/stat")?).read_line(&mut line)?;
    Ok(cpu_ticks(&line))
}

fn cpu_ticks(stat: &str) -> Option<(u64, u64)> {
    let mut fields = stat.lines().next()?.split_whitespace();
    if fields.next()? != "cpu" {
        return None;
    }
    // Linux already includes guest and guest_nice in user and nice.
    let (mut total, mut idle, mut count) = (0, 0, 0);
    for (index, value) in fields.take(8).enumerate() {
        let ticks = value.parse::<u64>().ok()?;
        total += ticks;
        if index == 3 || index == 4 {
            idle += ticks;
        }
        count += 1;
    }
    (count >= 4).then_some((total, idle))
}

fn cpu_percent(previous: (u64, u64), current: (u64, u64)) -> u64 {
    let total = current.0.saturating_sub(previous.0);
    let idle = current.1.saturating_sub(previous.1);
    (total.saturating_sub(idle) * 100)
        .checked_div(total)
        .unwrap_or(0)
}

fn memory_percent(info: &str) -> Option<u64> {
    let field = |key| -> Option<u64> {
        info.lines()
            .find_map(|line| line.strip_prefix(key))?
            .split_whitespace()
            .next()?
            .parse()
            .ok()
    };
    let total = field("MemTotal:")?;
    (100 * total.saturating_sub(field("MemAvailable:")?)).checked_div(total)
}

#[derive(Default)]
struct Battery {
    percent: Option<u8>,
    state: String,
    watts: Option<f64>,
    watt_hours: Option<f64>,
    full_wh: Option<f64>,
    charge_limit: Option<u8>,
    health: Option<f64>,
    cycles: Option<u32>,
    // Native units avoid guessing a nominal voltage on charge-only batteries.
    capacity: Option<(f64, f64, &'static str)>,
}

fn battery_reading(event: &str) -> Battery {
    let field = |key: &str| {
        event.lines().find_map(|line| {
            let (name, value) = line.strip_prefix("POWER_SUPPLY_")?.split_once('=')?;
            (name == key).then_some(value)
        })
    };
    let micro = |key| {
        field(key)?
            .parse::<i64>()
            .ok()
            .map(|n| n as f64 / 1_000_000.0)
    };
    let voltage = micro("VOLTAGE_NOW").filter(|v| *v > 0.0);
    let pair = |full, design, scale, unit| {
        let actual = micro(full).filter(|v| *v > 0.0)?;
        let rated = micro(design).filter(|v| *v > 0.0)?;
        Some((actual * scale, rated * scale, unit))
    };
    let capacity = pair("ENERGY_FULL", "ENERGY_FULL_DESIGN", 1.0, "Wh")
        .or_else(|| pair("CHARGE_FULL", "CHARGE_FULL_DESIGN", 1000.0, "mAh"));
    let full_wh = micro("ENERGY_FULL").or_else(|| Some(micro("CHARGE_FULL")? * voltage?));
    Battery {
        capacity,
        full_wh,
        charge_limit: None,
        health: capacity.map(|(full, rated, _)| full / rated * 100.0),
        cycles: field("CYCLE_COUNT").and_then(|v| v.parse().ok()),
        percent: field("CAPACITY").and_then(|v| v.parse().ok()),
        state: field("STATUS").unwrap_or("Unknown").to_owned(),
        watts: micro("POWER_NOW")
            .or_else(|| Some(micro("CURRENT_NOW")? * voltage?))
            .map(f64::abs),
        watt_hours: micro("ENERGY_NOW").or_else(|| Some(micro("CHARGE_NOW")? * voltage?)),
    }
}

// Inspect power supplies once per sample. Re-read live status on every tick
// so unplugging a charger or swapping a battery is visible immediately.
fn power_snapshot(supplies: &Path) -> (Battery, i8) {
    let mut batteries = Vec::new();
    let mut ac = -1;
    for item in fs::read_dir(supplies).into_iter().flatten().flatten() {
        if item.file_name().as_encoded_bytes().starts_with(b"BAT") {
            batteries.push(item.path());
            continue;
        }
        if ac == 1 {
            continue;
        }
        let path = item.path();
        let Ok(online) = fs::read_to_string(path.join("online")) else {
            continue;
        };
        if matches!(
            fs::read_to_string(path.join("type"))
                .unwrap_or_default()
                .trim(),
            "Mains" | "USB" | "USB_C" | "USB_PD" | "USB_DCP" | "Wireless"
        ) {
            match online.trim() {
                "1" => ac = 1,
                "0" => ac = 0,
                _ => {}
            }
        }
    }
    batteries.sort();
    let battery = batteries
        .iter()
        .find_map(|b| {
            let mut sample =
                battery_reading(&fs::read_to_string(b.join("uevent")).unwrap_or_default());
            if sample.percent.is_none() {
                sample.percent = fs::read_to_string(b.join("capacity"))
                    .ok()?
                    .trim()
                    .parse()
                    .ok();
                sample.state = fs::read_to_string(b.join("status"))
                    .unwrap_or_default()
                    .trim()
                    .to_owned();
            }
            if sample.state != "Discharging" {
                sample.charge_limit = fs::read_to_string(b.join("charge_control_end_threshold"))
                    .ok()
                    .and_then(|v| v.trim().parse().ok())
                    .filter(|v| (1..=100).contains(v));
            }
            sample.percent.map(|_| sample)
        })
        .unwrap_or_default();
    // A battery held at its charge limit can report "Not charging" on AC.
    match battery.state.as_str() {
        "Charging" => ac = 1,
        "Discharging" if ac != 1 => ac = 0,
        _ => {}
    }
    (battery, ac)
}

// Kernel protocol counters use different units: TCP segments, UDP datagrams and ICMP messages.
fn outgoing_counts(snmp: &str) -> Option<[u64; 3]> {
    let mut counts = [None; 3];
    let mut lines = snmp.lines();
    while let (Some(header), Some(values)) = (lines.next(), lines.next()) {
        let mut names = header.split_whitespace();
        let mut numbers = values.split_whitespace();
        let section = names.next()?;
        if numbers.next()? != section {
            return None;
        }
        let (index, key) = match section {
            "Tcp:" => (0, "OutSegs"),
            "Udp:" => (1, "OutDatagrams"),
            "Icmp:" => (2, "OutMsgs"),
            _ => continue,
        };
        counts[index] = names
            .zip(numbers)
            .find(|(name, _)| *name == key)?
            .1
            .parse()
            .ok();
    }
    Some([counts[0]?, counts[1]?, counts[2]?])
}

fn outgoing_rates(previous: &mut Option<(Instant, [u64; 3])>) -> [f64; 3] {
    let now = Instant::now();
    let current = fs::read_to_string("/proc/net/snmp")
        .ok()
        .and_then(|s| outgoing_counts(&s));
    let prior = std::mem::replace(previous, current.map(|counts| (now, counts)));
    if let (Some(counts), Some((last, old))) = (current, prior) {
        let elapsed = now.duration_since(last).as_secs_f64();
        if elapsed > 0.0 {
            return std::array::from_fn(|i| {
                counts[i]
                    .checked_sub(old[i])
                    .map_or(-1.0, |delta| delta as f64 / elapsed)
            });
        }
    }
    [-1.0; 3]
}

// sysfs entries here are symlinks. Match the former alphabetical selection,
// skipping incomplete devices while their drivers are still loading.
fn backlight_device(root: &Path) -> String {
    fs::read_dir(root)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|entry| {
            let path = entry.path();
            path.join("brightness").is_file() && path.join("max_brightness").is_file()
        })
        .filter_map(|entry| entry.file_name().into_string().ok())
        .filter(|name| !name.contains(['\n', '\r']))
        .min()
        .unwrap_or_default()
}

fn main() -> io::Result<()> {
    let mode = env::args().nth(1);
    let requested = mode.as_deref() == Some("--on-request");
    let seconds = mode.and_then(|s| s.parse::<u64>().ok()).unwrap_or(2).max(1);
    let mut previous = (0, 0);
    let mut widgets = widgets::Sampler::default();
    let mut processes = processes::Sampler::default();
    let mut growth = processes::growth::Watch::default();
    let mut metrics = widgets::Metrics::standard();
    let mut previous_network = None;
    let mut backlight = None;
    let backlight_root = Path::new("/sys/class/backlight");
    let mut output = io::stdout().lock();
    let mut requests = io::stdin().lock().lines();
    loop {
        let cpu = system_ticks()?
            .map(|ticks| {
                let percent = cpu_percent(previous, ticks);
                previous = ticks;
                percent
            })
            .unwrap_or(0);
        let mem = memory_percent(&fs::read_to_string("/proc/meminfo")?).unwrap_or(0);
        let uptime = fs::read_to_string("/proc/uptime")?;
        let uptime = uptime.split('.').next().unwrap_or("0");
        let (battery, ac) = power_snapshot(Path::new("/sys/class/power_supply"));
        let (full, rated, unit) = battery.capacity.unwrap_or((-1.0, -1.0, "-"));
        let bat = battery.percent.map(i16::from).unwrap_or(-1);
        let charging = matches!(battery.state.as_str(), "Charging" | "Full");
        let discharging = battery.state == "Discharging";
        let [tcp, udp, icmp] = if metrics.packets {
            outgoing_rates(&mut previous_network)
        } else {
            previous_network = None;
            [-1.0; 3]
        };
        writeln!(
            output,
            "telemetry {cpu} {mem} {bat} {} {uptime} {tcp:.2} {udp:.2} {icmp:.2} {} {:.4} {:.4} {} {:.1} {} {full:.3} {rated:.3} {unit} {ac} {} {:.4}",
            u8::from(charging),
            u8::from(discharging),
            battery.watts.unwrap_or(-1.0),
            battery.watt_hours.unwrap_or(-1.0),
            battery.state.replace(' ', "_"),
            battery.health.unwrap_or(-1.0),
            battery.cycles.map(i64::from).unwrap_or(-1),
            battery.charge_limit.unwrap_or(100),
            battery.full_wh.unwrap_or(-1.0)
        )?;
        if let Some(frame) = widgets.sample(metrics) {
            writeln!(output, "widgets {frame}")?;
        }
        // Detect hotplug on existing ticks only. No polling thread or timer.
        if let Some((last, device)) = &mut backlight {
            if Instant::now().duration_since(*last) >= Duration::from_secs(30) {
                *last = Instant::now();
                let current = backlight_device(backlight_root);
                if *device != current {
                    writeln!(output, "backlight {current}")?;
                    *device = current;
                }
            }
        }
        output.flush()?;
        if requested {
            loop {
                match requests.next().transpose()? {
                    Some(line) if line == "backlight on" => {
                        let device = backlight_device(backlight_root);
                        writeln!(output, "backlight {device}")?;
                        output.flush()?;
                        backlight = Some((Instant::now(), device));
                    }
                    Some(line) if line == "backlight off" => backlight = None,
                    Some(line) if line == "growth off" => {
                        growth = processes::growth::Watch::default();
                    }
                    Some(line) if line == "growth" => {
                        writeln!(output, "growth {}", growth.sample())?;
                        output.flush()?;
                    }
                    Some(line) if line == "thermal" => {
                        writeln!(
                            output,
                            "thermal {}",
                            thermal::snapshot(Path::new("/sys/class/hwmon"))
                        )?;
                        output.flush()?;
                    }
                    Some(line) if line.starts_with("tasks ") => {
                        writeln!(output, "tasks {}", processes.sample(&line))?;
                        output.flush()?;
                    }
                    Some(line) if line.starts_with("history ") => {
                        history::handle(&line[8..], &mut output)?;
                    }
                    Some(line) => {
                        if let Some(request) = widgets::Metrics::parse(&line) {
                            metrics = request;
                            break;
                        }
                    }
                    None => return Ok(()),
                }
            }
        } else {
            thread::sleep(Duration::from_secs(seconds));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn backlight_requires_a_complete_device_and_follows_symlinks() {
        let root = env::temp_dir().join(format!("backlight-test-{}", std::process::id()));
        let devices = root.join("backlight");
        let panel = root.join("panel");
        assert_eq!(backlight_device(&devices), "");
        fs::create_dir_all(devices.join("acpi_video0")).unwrap();
        fs::create_dir_all(&panel).unwrap();
        fs::write(panel.join("brightness"), "42").unwrap();
        std::os::unix::fs::symlink(&panel, devices.join("intel_backlight")).unwrap();
        assert_eq!(backlight_device(&devices), "");
        fs::write(panel.join("max_brightness"), "100").unwrap();
        assert_eq!(backlight_device(&devices), "intel_backlight");
        std::os::unix::fs::symlink(&panel, devices.join("amdgpu_bl0")).unwrap();
        assert_eq!(backlight_device(&devices), "amdgpu_bl0");
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn ac_limit_and_unplug() {
        let path = env::temp_dir().join(format!("power-test-{}", std::process::id()));
        let ac = path.join("ACAD");
        fs::create_dir_all(&ac).unwrap();
        fs::write(ac.join("type"), "Mains\n").unwrap();
        fs::write(ac.join("online"), "1\n").unwrap();
        let panel = path.join("BAT0");
        fs::create_dir_all(&panel).unwrap();
        fs::write(panel.join("capacity"), "80").unwrap();
        fs::write(panel.join("status"), "Not charging").unwrap();
        let (battery, connected) = power_snapshot(&path);
        assert_eq!(battery.percent, Some(80));
        assert_eq!(connected, 1);
        fs::write(ac.join("online"), "0\n").unwrap();
        assert_eq!(power_snapshot(&path).1, 0);
        fs::remove_dir_all(&ac).unwrap();
        fs::write(panel.join("status"), "Discharging").unwrap();
        assert_eq!(power_snapshot(&path).1, 0);
        fs::remove_dir_all(&path).unwrap();
        assert_eq!(power_snapshot(&path).1, -1);
    }

    #[test]
    fn charge_threshold_and_energy() {
        let root = env::temp_dir().join(format!("charge-test-{}", std::process::id()));
        let dir = root.join("BAT7");
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("uevent"), "POWER_SUPPLY_VOLTAGE_NOW=16000000\nPOWER_SUPPLY_CURRENT_NOW=1500000\nPOWER_SUPPLY_CHARGE_NOW=2000000\nPOWER_SUPPLY_CHARGE_FULL=4000000\nPOWER_SUPPLY_CAPACITY=50\nPOWER_SUPPLY_STATUS=Charging").unwrap();
        fs::write(dir.join("charge_control_end_threshold"), "80\n").unwrap();
        let (b, ac) = power_snapshot(&root);
        assert_eq!(ac, 1);
        assert_eq!(b.charge_limit, Some(80));
        assert_eq!(b.watt_hours, Some(32.0));
        assert_eq!(b.full_wh, Some(64.0));
        assert_eq!(b.watts, Some(24.0));
        fs::write(dir.join("charge_control_end_threshold"), "999\n").unwrap();
        assert_eq!(power_snapshot(&root).0.charge_limit, None);
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn battery_units() {
        let current = battery_reading(
            "POWER_SUPPLY_CURRENT_NOW=-500000\nPOWER_SUPPLY_VOLTAGE_NOW=16000000\nPOWER_SUPPLY_CHARGE_NOW=2000000",
        );
        assert_eq!(current.watts, Some(8.0));
        assert_eq!(current.watt_hours, Some(32.0));
        let direct =
            battery_reading("POWER_SUPPLY_POWER_NOW=8500000\nPOWER_SUPPLY_ENERGY_NOW=12000000");
        assert_eq!(direct.watts, Some(8.5));
        assert_eq!(direct.watt_hours, Some(12.0));
        assert_eq!(battery_reading("").watts, None);
        let b = battery_reading(
            "POWER_SUPPLY_ENERGY_FULL=40000000\nPOWER_SUPPLY_ENERGY_FULL_DESIGN=50000000\nPOWER_SUPPLY_CYCLE_COUNT=45",
        );
        assert_eq!(b.health, Some(80.0));
        assert_eq!(b.capacity, Some((40.0, 50.0, "Wh")));
        let q = battery_reading(
            "POWER_SUPPLY_CHARGE_FULL=4250000\nPOWER_SUPPLY_CHARGE_FULL_DESIGN=5000000",
        );
        assert_eq!(q.capacity, Some((4250.0, 5000.0, "mAh")));
        assert_eq!(b.cycles, Some(45));
        assert_eq!(
            battery_reading(
                "POWER_SUPPLY_CHARGE_FULL=15000\nPOWER_SUPPLY_CHARGE_FULL_DESIGN=20000"
            )
            .health,
            Some(75.0)
        );
        assert!(
            battery_reading("POWER_SUPPLY_ENERGY_FULL=1\nPOWER_SUPPLY_ENERGY_FULL_DESIGN=0")
                .health
                .is_none()
        );
    }

    #[test]
    fn protocol_counters_follow_column_names() {
        let sample = "Tcp: InSegs OutSegs\nTcp: 19 31\nUdp: OutDatagrams InDatagrams\nUdp: 17 2\nIcmp: OutErrors OutMsgs\nIcmp: 0 3\n";
        assert_eq!(outgoing_counts(sample), Some([31, 17, 3]));
        assert_eq!(outgoing_counts("Tcp: OutSegs\nTcp: 5\n"), None);
    }

    #[test]
    fn linux_counters() {
        assert_eq!(cpu_ticks("cpu 30 0 20 40 10 0 0 0 15 0"), Some((100, 50)));
        assert_eq!(cpu_percent((100, 50), (200, 80)), 70);
        assert_eq!(cpu_percent((100, 50), (100, 50)), 0);
        assert_eq!(
            memory_percent("MemAvailable: 20 kB\nMemTotal: 80 kB"),
            Some(75)
        );
    }
}
