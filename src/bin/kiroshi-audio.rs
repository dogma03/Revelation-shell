use kiroshi_calc::audio;
use std::{
    env,
    io::{self, Write},
};

fn main() -> io::Result<()> {
    let args: Vec<String> = env::args().skip(1).collect();
    let args: Vec<_> = args.iter().map(String::as_str).collect();
    match args.as_slice() {
        [] => {
            let mut out = io::stdout().lock();
            audio::watch(|state| {
                if writeln!(out, "{}", state.json())
                    .and_then(|_| out.flush())
                    .is_err()
                {
                    std::process::exit(0)
                }
            });
            Ok(())
        }
        commands => audio::control(commands),
    }
}
