// wl-paste supplies one clipboard event on stdin. Only ordinary text events
// are forwarded to the launcher's in-memory model.
use std::{
    env,
    io::{self, Read, Write},
};

fn main() -> io::Result<()> {
    if env::var("CLIPBOARD_STATE").as_deref() != Ok("data") {
        return Ok(());
    }
    const LIMIT: usize = 64 * 1024;
    let mut bytes = Vec::new();
    io::stdin()
        .take((LIMIT + 1) as u64)
        .read_to_end(&mut bytes)?;
    if bytes.is_empty()
        || bytes.len() > LIMIT
        || bytes.contains(&0)
        || std::str::from_utf8(&bytes).is_err()
    {
        return Ok(());
    }
    // Percent encoding preserves newlines and trailing spaces in a single frame.
    let hex = b"0123456789ABCDEF";
    let mut frame = Vec::with_capacity(3 * bytes.len() + 1);
    for byte in bytes {
        frame.extend_from_slice(&[b'%', hex[(byte >> 4) as usize], hex[(byte & 15) as usize]]);
    }
    frame.push(b'\n');
    io::stdout().lock().write_all(&frame)
}
