use kiroshi_calc::quote_json;
use std::{
    collections::{BTreeSet, HashMap},
    fs,
    path::Path,
};

#[derive(Default)]
pub struct Sampler {
    total: u64,
    ticks: HashMap<(u32, u64), u64>,
}

struct Sample {
    name: String,
    start: u64,
    ticks: u64,
    rss: u64,
}

fn stat(data: &str) -> Option<Sample> {
    let (prefix, rest) = data.rsplit_once(") ")?;
    let name = prefix.split_once('(')?.1.to_string();
    let mut fields = rest.split_whitespace(); // Linux proc_pid_stat fields start at 3.
    let user: u64 = fields.nth(11)?.parse().ok()?;
    let system = fields.next()?.parse().ok()?;
    let start = fields.nth(6)?.parse().ok()?;
    let rss = fields.nth(1)?.parse().ok()?;
    Some(Sample {
        name,
        start,
        ticks: user.saturating_add(system),
        rss,
    })
}

fn video_path(path: &Path) -> bool {
    path.strip_prefix("/dev")
        .ok()
        .and_then(Path::to_str)
        .and_then(|s| s.strip_prefix("video"))
        .is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()))
}

fn uses_camera(dir: &Path) -> bool {
    dir.join("fd")
        .read_dir()
        .into_iter()
        .flatten()
        .flatten()
        .any(|fd| fs::read_link(fd.path()).is_ok_and(|p| video_path(&p)))
}

impl Sampler {
    // CPU shares are relative to all host CPU ticks, like the panel's CPU meter.
    // Match the start tick as well as the pid to exclude recycled process IDs.
    pub fn sample(&mut self, request: &str) -> String {
        let rank = request.split_whitespace().nth(1).unwrap_or("off");
        let top = rank == "cpu" || rank == "mem";
        let video = request.ends_with(" camera")
            && fs::read_dir("/dev")
                .is_ok_and(|mut list| list.any(|e| e.is_ok_and(|entry| video_path(&entry.path()))));
        let mut rows = Vec::new();
        let mut cameras = BTreeSet::new();
        let mut next = HashMap::new();
        let total = if top {
            fs::read_to_string("/proc/stat")
                .ok()
                .and_then(|s| super::cpu_ticks(&s))
                .map_or(0, |t| t.0)
        } else {
            0
        };
        let span = total.saturating_sub(self.total);
        if top || video {
            for entry in fs::read_dir("/proc").into_iter().flatten().flatten() {
                let Ok(pid) = entry.file_name().to_string_lossy().parse::<u32>() else {
                    continue;
                };
                let dir = entry.path();
                if !top && !uses_camera(&dir) {
                    continue;
                }
                let Some(s) = fs::read_to_string(dir.join("stat"))
                    .ok()
                    .and_then(|line| stat(&line))
                else {
                    continue;
                };
                if video
                    && (!top || uses_camera(&dir))
                    && !matches!(
                        s.name.as_str(),
                        "pipewire" | "wireplumber" | "pipewire-pulse"
                    )
                {
                    cameras.insert(quote_json(&s.name));
                }
                if !top || s.rss == 0 {
                    continue;
                }
                let key = (pid, s.start);
                next.insert(key, s.ticks);
                let pct = self
                    .ticks
                    .get(&key)
                    .and_then(|old| s.ticks.checked_sub(*old))
                    .filter(|_| span > 0)
                    .map(|t| (t as f64 * 100.0 / span as f64).min(100.0));
                rows.push((s.name, pct, s.rss));
            }
        }
        self.total = total;
        self.ticks = next;
        rows.sort_by(|a, b| {
            let cpu = b.1.unwrap_or(0.0).total_cmp(&a.1.unwrap_or(0.0));
            let mem = b.2.cmp(&a.2);
            if rank == "mem" {
                mem.then(cpu)
            } else {
                cpu.then(mem)
            }
        });
        unsafe extern "C" {
            fn getpagesize() -> i32;
        }
        // Linux returns the page size in bytes, with no inputs or pointers.
        let page = unsafe { getpagesize() } as f64 / 1048576.0;
        let apps = rows
            .into_iter()
            .take(5)
            .map(|(name, cpu, rss)| {
                format!(
                    "[{},{:.1},{:.1}]",
                    quote_json(&name),
                    cpu.unwrap_or(-1.0),
                    rss as f64 * page
                )
            })
            .collect::<Vec<_>>()
            .join(",");
        format!(
            r#"{{"apps":[{}],"cameras":[{}]}}"#,
            apps,
            cameras.into_iter().collect::<Vec<_>>().join(",")
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn proc_fields_and_devices() {
        let s =
            stat("77 (test ) runner) S 1 2 3 4 5 6 7 8 9 10 11 18 0 0 20 0 1 0 9088 44000 121 0")
                .unwrap();
        assert_eq!(
            (s.name.as_str(), s.ticks, s.start, s.rss),
            ("test ) runner", 29, 9088, 121)
        );
        assert!(stat("77 invalid").is_none());
        assert!(video_path(Path::new("/dev/video12")));
        assert!(!video_path(Path::new("/dev/video")));
        assert!(!video_path(Path::new("/tmp/video0")));
        let mut s = Sampler::default();
        assert_eq!(s.sample("tasks off"), r#"{"apps":[],"cameras":[]}"#);
    }
}
