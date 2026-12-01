use std::{
    env,
    io::{self, BufRead, BufReader, Read, Write},
    os::unix::net::UnixStream,
    thread,
    time::Duration,
};

fn watch(socket: impl Read + Write, out: &mut impl Write) -> io::Result<()> {
    kiroshi_calc::layout::events(socket, |line| {
        writeln!(out, "{line}")?;
        out.flush()
    })
}

fn switch(mut socket: impl Read + Write) -> io::Result<()> {
    socket.write_all(b"dispatch switch_keyboard_layout\n")?;
    let mut reply = String::new();
    BufReader::new(socket).read_line(&mut reply)?;
    if !reply.contains("\"success\":true") {
        return Err(io::Error::other(format!("Mango: {reply}")));
    }
    Ok(())
}

fn main() -> io::Result<()> {
    let path = env::var_os("MANGO_INSTANCE_SIGNATURE")
        .ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, "Missing Mango IPC socket path"))?;
    if env::args().nth(1).as_deref() == Some("next") {
        let socket = UnixStream::connect(path)?;
        socket.set_read_timeout(Some(Duration::from_secs(2)))?;
        return switch(socket);
    }

    let mut out = io::stdout().lock();
    loop {
        if let Ok(socket) = UnixStream::connect(&path) {
            // A compositor disconnect ends the subscription. Reconnect below.
            let _ = watch(socket, &mut out);
        }
        // Clear the stale layout while waiting for Mango to return.
        writeln!(out, "{{}}")?;
        out.flush()?;
        thread::sleep(Duration::from_secs(2));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn subscription_and_click() -> io::Result<()> {
        let (client, server) = UnixStream::pair()?;
        let client = std::fs::File::from(std::os::fd::OwnedFd::from(client));
        let mut server = std::fs::File::from(std::os::fd::OwnedFd::from(server));
        let watcher = thread::spawn(move || {
            let mut output = Vec::new();
            watch(client, &mut output).unwrap();
            output
        });
        let mut cmd = String::new();
        BufReader::new(&server).read_line(&mut cmd)?;
        assert_eq!(cmd, "watch keyboardlayout\n");
        let events = b"{\"layout\":\"English (US)\"}\n{\"layout\":\"Russian\"}\n";
        server.write_all(events)?;
        drop(server);
        assert_eq!(watcher.join().unwrap(), events);
        let (client, server) = UnixStream::pair()?;
        let client = std::fs::File::from(std::os::fd::OwnedFd::from(client));
        let mut server = std::fs::File::from(std::os::fd::OwnedFd::from(server));
        let click = thread::spawn(move || switch(client));
        cmd.clear();
        BufReader::new(&server).read_line(&mut cmd)?;
        assert_eq!(cmd, "dispatch switch_keyboard_layout\n");
        server.write_all(b"{\"success\":true}\n")?;
        click.join().unwrap()
    }
}
