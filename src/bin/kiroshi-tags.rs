use kiroshi_calc::tags;
use std::io::{self, Write};
fn main() -> io::Result<()> {
    let mut stdout = io::stdout().lock();
    tags::watch(|rows| {
        writeln!(stdout, "{}", tags::json(rows))?;
        stdout.flush()
    })
}
