// Watch the wallpaper directory and its immediate subdirectories on Linux.
use std::{
    env,
    ffi::{c_int, CString},
    fs::{self, File},
    io::{self, Read, Write},
    os::fd::{AsRawFd, FromRawFd},
    path::{Path, PathBuf},
    time::SystemTime,
};

#[repr(C)]
struct PollFd {
    fd: c_int,
    events: i16,
    revents: i16,
}
extern "C" {
    fn inotify_init1(flags: c_int) -> c_int;
    fn inotify_add_watch(fd: c_int, path: *const std::ffi::c_char, mask: u32) -> c_int;
    fn poll(fds: *mut PollFd, count: usize, timeout: c_int) -> c_int;
}
fn watch(fd: &File, path: &Path) -> io::Result<()> {
    let name = CString::new(path.as_os_str().as_encoded_bytes())?;
    // Attribute change, completed write, move, create, delete, move/delete self.
    let mask = 0x04 | 0x08 | 0x40 | 0x80 | 0x100 | 0x200 | 0x400 | 0x800;
    if unsafe { inotify_add_watch(fd.as_raw_fd(), name.as_ptr(), mask) } < 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(())
}

fn collect(
    dir: &Path,
    fd: &File,
    nested: bool,
    files: &mut Vec<(SystemTime, PathBuf)>,
) -> io::Result<()> {
    watch(fd, dir)?;
    for entry in fs::read_dir(dir)?.flatten() {
        let path = entry.path();
        let Ok(kind) = entry.file_type() else {
            continue;
        };
        if kind.is_dir() && !nested {
            // A subdirectory may be moved or removed while scanning it.
            let _ = collect(&path, fd, true, files);
            continue;
        }
        if !path.extension().and_then(|e| e.to_str()).is_some_and(|e| {
            ["jpg", "jpeg", "png", "webp"]
                .iter()
                .any(|ext| e.eq_ignore_ascii_case(ext))
        }) {
            continue;
        }
        if let Ok(meta) = fs::metadata(&path) {
            if meta.is_file() {
                files.push((meta.modified().unwrap_or(SystemTime::UNIX_EPOCH), path));
            }
        }
    }
    Ok(())
}

fn main() -> io::Result<()> {
    let dir = env::args_os()
        .nth(1)
        .map(PathBuf::from)
        .ok_or_else(|| io::Error::other("expected wallpaper directory"))?;
    let mut output = io::stdout().lock();
    let mut previous = None;
    loop {
        // Install watches before enumeration so changes during a scan are queued.
        let raw = unsafe { inotify_init1(0) };
        if raw < 0 {
            return Err(io::Error::last_os_error());
        }
        let fd = unsafe { File::from_raw_fd(raw) };
        let mut files = Vec::new();
        if let Err(e) = collect(&dir, &fd, false, &mut files) {
            if let Some(parent) = dir.parent() {
                watch(&fd, parent)?;
            }
            // Cover creation between the failed scan and adding the parent watch.
            if e.kind() == io::ErrorKind::NotFound && dir.is_dir() {
                continue;
            }
        }
        files.sort_by(|(at, ap), (bt, bp)| bt.cmp(at).then_with(|| ap.cmp(bp)));
        if previous.as_ref() != Some(&files) {
            let encoded = files
                .iter()
                .filter_map(|(_, path)| path.to_str())
                .map(kiroshi_calc::quote_json)
                .collect::<Vec<_>>()
                .join(",");
            writeln!(output, "[{encoded}]")?;
            output.flush()?;
            previous = Some(files);
        }
        let mut fds = [
            PollFd {
                fd: fd.as_raw_fd(),
                events: 1,
                revents: 0,
            },
            PollFd {
                fd: 0,
                events: 1,
                revents: 0,
            },
        ];
        loop {
            if unsafe { poll(fds.as_mut_ptr(), fds.len(), -1) } >= 0 {
                break;
            }
            let err = io::Error::last_os_error();
            if err.kind() != io::ErrorKind::Interrupted {
                return Err(err);
            }
        }
        if fds[1].revents != 0 && io::stdin().read(&mut [0; 128])? == 0 {
            return Ok(());
        }
        // Rebuild the descriptor after either event, replacing stale subdirectory watches.
    }
}
