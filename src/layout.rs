use std::io::{self, BufRead, BufReader, Read, Write};

pub fn events(
    mut socket: impl Read + Write,
    mut event: impl FnMut(&str) -> io::Result<()>,
) -> io::Result<()> {
    socket.write_all(b"watch keyboardlayout\n")?;
    for line in BufReader::new(socket).lines() {
        event(&line?)?;
    }
    Ok(())
}

pub fn label(event: &str) -> String {
    let name = crate::json::Document::parse(event)
        .and_then(|d| d.root().get(c"layout").map(|v| v.text()))
        .unwrap_or_default();
    match name.as_str() {
        "English (US)" => "US".into(),
        "Russian" => "RU".into(),
        _ => name,
    }
}
