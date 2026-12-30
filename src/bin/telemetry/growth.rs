//! Session-only, bounded RSS trends. A single spike is not a leak diagnosis.
use super::{page_mib, stat};
use kiroshi_calc::quote_json;
use std::{
    collections::{HashMap, VecDeque},
    fs,
    os::unix::fs::MetadataExt,
    time::Instant,
};

type Identity = (u32, u64);
const MAX_PROCESSES: usize = 2048;
const SAMPLES: usize = 25; // two hours at five-minute intervals

#[derive(Default)]
pub struct Watch {
    last: Option<Instant>,
    series: HashMap<Identity, VecDeque<u32>>,
}

fn sustained(history: &VecDeque<u32>) -> bool {
    if history.len() < SAMPLES {
        return false;
    }
    // Six consecutive twenty-minute changes. Require multiple separate
    // increases, a significant total delta and no large retracement.
    let mut rises = 0;
    for i in 0..6 {
        let from = history[i * 4];
        let to = history[(i + 1) * 4];
        if from > to.saturating_add(16) {
            return false;
        }
        if to > from.saturating_add(4) {
            rises += 1;
        }
    }
    let delta = history[SAMPLES - 1].saturating_sub(history[0]);
    rises >= 5 && delta >= 128 && delta.saturating_mul(10) >= history[0]
}

impl Watch {
    pub fn sample(&mut self) -> String {
        let now = Instant::now();
        if self
            .last
            .is_some_and(|t| now.duration_since(t).as_secs() > 480)
        {
            self.series.clear();
        }
        self.last = Some(now);
        let Ok(owner) = fs::metadata("/proc/self") else {
            return "null".into();
        };
        let Ok(paths) = fs::read_dir("/proc") else {
            return "null".into();
        };
        let page = page_mib();
        let mut values = Vec::new();
        for entry in paths.flatten() {
            let Ok(pid) = entry.file_name().to_string_lossy().parse::<u32>() else {
                continue;
            };
            if !entry.metadata().is_ok_and(|m| m.uid() == owner.uid()) {
                continue;
            }
            let Ok(text) = fs::read_to_string(entry.path().join("stat")) else {
                continue;
            };
            let Some(row) = stat(&text) else { continue };
            if row.rss == 0 {
                continue;
            }
            values.push((
                (pid, row.start),
                row.name.to_owned(),
                (row.rss as f64 * page).round() as u32,
            ));
        }
        self.update(values)
    }

    fn update(&mut self, mut samples: Vec<(Identity, String, u32)>) -> String {
        samples.sort_unstable_by_key(|row| std::cmp::Reverse(row.2));
        samples.truncate(MAX_PROCESSES);
        let mut next = HashMap::with_capacity(samples.len());
        let mut trends = Vec::new();
        let mut longest = 0;
        for (key, name, rss) in samples {
            let mut data = self.series.remove(&key).unwrap_or_default();
            if data.len() == SAMPLES {
                data.pop_front();
            }
            data.push_back(rss);
            longest = longest.max(data.len());
            let delta = rss.saturating_sub(data[0]);
            if delta > 0 {
                trends.push((sustained(&data), delta, key, name));
            }
            next.insert(key, data);
        }
        self.series = next;
        trends.sort_unstable_by_key(|x| std::cmp::Reverse((x.0, x.1)));
        let flagged = trends.iter().filter(|row| row.0).count();
        let rows = trends
            .into_iter()
            .take(12)
            .map(|(flag, delta, key, name)| {
                let points = &self.series[&key];
                format!(
                    r#"{{"name":{},"pid":{},"flag":{flag},"delta":{delta},"points":{points:?}}}"#,
                    quote_json(&name),
                    key.0
                )
            })
            .collect::<Vec<_>>()
            .join(",");
        format!(
            r#"{{"count":{},"samples":{longest},"flagged":{flagged},"rows":[{rows}]}}"#,
            self.series.len()
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sustained_growth_not_spikes() {
        assert!(sustained(&(0..25).map(|i| 30 + i * 8).collect()));
        assert!(!sustained(&(0..24).map(|i| 30 + i * 8).collect()));
        assert!(!sustained(
            &(0..25).map(|i| if i >= 8 { 400 } else { 30 }).collect()
        ));
        assert!(!sustained(&(0..25).map(|i| 30 + i * 2).collect()));
        assert!(!sustained(&(0..25).map(|i| 8000 + i * 8).collect()));
        assert!(!sustained(
            &(0..25)
                .map(|i| if i == 16 { 0 } else { 30 + i * 8 })
                .collect()
        ));
    }

    #[test]
    fn independent_lifetimes_and_bounded_samples() {
        let mut watch = Watch::default();
        for i in 0..40 {
            watch.update(vec![((7, 1), "demo".to_owned(), 18 + i * 10)]);
        }
        let result = watch.update(vec![((7, 1), "demo".to_owned(), 418)]);
        assert!(result.contains("\"flagged\":1") && result.contains("\"samples\":25"));
        let result = watch.update(vec![((7, 2), "other".to_owned(), 510)]);
        assert!(!result.contains("demo"));
        assert!(result.contains("\"samples\":1"));
        watch.update(vec![]);
        assert!(watch.series.is_empty());
    }
}
