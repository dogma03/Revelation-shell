use std::{
    env, fs,
    io::{self, Read, Write},
    os::unix::fs::{DirBuilderExt, OpenOptionsExt},
    path::{Path, PathBuf},
};

const MAX_BYTES: usize = 128 * 1024;

fn directory() -> io::Result<PathBuf> {
    env::var_os("XDG_STATE_HOME")
        .filter(|dir| !dir.is_empty())
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|home| PathBuf::from(home).join(".local/state")))
        .map(|dir| dir.join("kiroshi"))
        .ok_or_else(|| io::Error::other("HOME"))
}

// Only the bounded, single-line journals may be read or replaced. Never
// let a discarded write truncate a previous day's final sample.
fn journal(dir: &Path, name: &str, action: &str) -> io::Result<Option<String>> {
    let filename = match name {
        "activity" => "activity-today.json",
        "battery" => "battery-day.json",
        "wear" => "battery-health.json",
        "stalls" => "shell-stalls.json",
        _ => return Err(io::Error::other("unknown journal")),
    };
    let path = dir.join(filename);
    if action == "read" {
        let mut data = String::new();
        match fs::File::open(&path) {
            Ok(f) => {
                f.take(MAX_BYTES as u64 + 1).read_to_string(&mut data)?;
                if data.len() > MAX_BYTES || data.contains(['\n', '\r']) {
                    return Err(io::Error::other("invalid journal"));
                }
            }
            Err(e) if e.kind() == io::ErrorKind::NotFound => data.push_str("null"),
            Err(e) => return Err(e),
        }
        return Ok(Some(data));
    }
    if action == "clear" {
        match fs::remove_file(&path) {
            Err(e) if e.kind() != io::ErrorKind::NotFound => return Err(e),
            _ => return Ok(None),
        }
    }
    if !action.starts_with('[')
        || !action.ends_with(']')
        || action.len() > MAX_BYTES
        || action.contains(['\n', '\r'])
    {
        return Err(io::Error::other("invalid record"));
    }
    fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(dir)?;
    let tmp = dir.join(format!(".{filename}.{}", std::process::id()));
    let mut file = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(&tmp)?;
    if let Err(e) = file
        .write_all(action.as_bytes())
        .and_then(|_| fs::rename(&tmp, &path))
    {
        let _ = fs::remove_file(tmp);
        return Err(e);
    }
    Ok(None)
}

pub fn handle(line: &str, out: &mut impl Write) -> io::Result<()> {
    let Some((name, action)) = line.split_once(' ') else {
        return Ok(());
    };
    let result = directory().and_then(|dir| journal(&dir, name, action));
    if action == "clear" {
        let status = if result.is_ok() { "ok" } else { "failed" };
        writeln!(out, "history cleared {name} {status}")?;
        return out.flush();
    }
    match result {
        Ok(Some(json)) => writeln!(out, "history {name} {json}")?,
        Ok(None) => return Ok(()),
        // Keep telemetry alive even on a read-only filesystem.
        Err(_) => writeln!(out, "history {name} error")?,
    }
    out.flush()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    #[test]
    fn bounded_private_files() {
        let dir = env::temp_dir().join(format!("kiroshi-journals-{}", std::process::id()));
        fs::create_dir(&dir).unwrap();
        let record = r#"["2026-12-26",[["foot",123]]]"#;
        assert!(journal(&dir, "../file", "read").is_err());
        assert!(journal(&dir, "activity", record).unwrap().is_none());
        assert!(journal(&dir, "activity", "[\n]").is_err());
        assert!(journal(&dir, "battery", &format!("[{}]", "8".repeat(MAX_BYTES))).is_err());
        assert_eq!(journal(&dir, "activity", "read").unwrap().unwrap(), record);
        assert_eq!(
            fs::metadata(dir.join("activity-today.json"))
                .unwrap()
                .permissions()
                .mode()
                & 0o777,
            0o600
        );
        assert_eq!(journal(&dir, "battery", "read").unwrap().unwrap(), "null");
        assert!(journal(&dir, "activity", "clear").unwrap().is_none());
        assert!(journal(&dir, "activity", "clear").unwrap().is_none());
        fs::create_dir(dir.join("battery-day.json")).unwrap();
        assert!(journal(&dir, "battery", "clear").is_err());
        assert_eq!(journal(&dir, "activity", "read").unwrap().unwrap(), "null");
        fs::remove_dir(dir.join("battery-day.json")).unwrap();
        fs::remove_dir(dir).unwrap();
    }
}
