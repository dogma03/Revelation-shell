use std::{
    env, fs,
    io::{self, BufRead, Write},
    path::Path,
    thread,
    time::Duration,
};

fn cpu_ticks(stat: &str) -> Option<(u64, u64)> {
    let mut fields = stat.lines().next()?.split_whitespace();
    if fields.next()? != "cpu" {
        return None;
    }
    // Linux already includes guest and guest_nice in user and nice.
    let ticks: Vec<u64> = fields
        .take(8)
        .map(str::parse)
        .collect::<Result<_, _>>()
        .ok()?;
    Some((
        ticks.iter().sum(),
        ticks.get(3)? + ticks.get(4).unwrap_or(&0),
    ))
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

fn battery(supplies: &Path) -> Option<(u8, bool)> {
    let mut batteries: Vec<_> = fs::read_dir(supplies)
        .ok()?
        .flatten()
        .filter(|e| e.file_name().as_encoded_bytes().starts_with(b"BAT"))
        .map(|e| e.path())
        .collect();
    batteries.sort();
    batteries.iter().find_map(|b| {
        let capacity = fs::read_to_string(b.join("capacity"))
            .ok()?
            .trim()
            .parse()
            .ok()?;
        let status = fs::read_to_string(b.join("status")).unwrap_or_default();
        Some((capacity, matches!(status.trim(), "Charging" | "Full")))
    })
}

fn main() -> io::Result<()> {
    let mode = env::args().nth(1);
    let requested = mode.as_deref() == Some("--on-request");
    let seconds = mode
        .and_then(|s| s.parse::<u64>().ok())
        .unwrap_or(2)
        .max(1);
    let mut previous = (0, 0);
    let mut output = io::stdout().lock();
    let mut requests = io::stdin().lock().lines();
    loop {
        let cpu = cpu_ticks(&fs::read_to_string("/proc/stat")?)
            .map(|ticks| {
                let percent = cpu_percent(previous, ticks);
                previous = ticks;
                percent
            })
            .unwrap_or(0);
        let mem = memory_percent(&fs::read_to_string("/proc/meminfo")?).unwrap_or(0);
        let uptime = fs::read_to_string("/proc/uptime")?;
        let uptime = uptime.split('.').next().unwrap_or("0");
        let (bat, charging) = battery(Path::new("/sys/class/power_supply"))
            .map(|(level, charging)| (i16::from(level), charging))
            .unwrap_or((-1, false));
        writeln!(
            output,
            "telemetry {cpu} {mem} {bat} {} {uptime}",
            u8::from(charging)
        )?;
        output.flush()?;
        if requested {
            loop {
                match requests.next().transpose()? {
                    Some(line) if line == "sample" => break,
                    None => return Ok(()),
                    _ => continue,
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
