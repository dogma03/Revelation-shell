use std::{io, process::Command};

fn qs(args: &[&str]) -> io::Result<String> {
    let out = Command::new("qs")
        .env("NO_COLOR", "1")
        .args(args)
        .output()
        .map_err(|e| io::Error::other(format!("Не удалось запустить qs: {e}")))?;
    if !out.status.success() {
        let detail = String::from_utf8_lossy(&out.stderr);
        return Err(io::Error::other(format!(
            "qs {}: {} ({})",
            args[0],
            detail.trim(),
            out.status
        )));
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

fn load_status(log: &str) -> String {
    let mut status = "В журнале нет результата загрузки.";
    let mut causes = Vec::new();
    let mut failed = false;
    for line in log.lines().map(str::trim) {
        match line {
            "INFO: Configuration Loaded" => {
                status = "Последняя загрузка завершилась успешно.";
                failed = false;
                causes.clear();
            }
            "ERROR: Failed to load configuration" => {
                status = "Последняя загрузка завершилась ошибкой.";
                failed = true;
                causes.clear();
            }
            "INFO: Reloading configuration..." => {
                status = "Перезагрузка началась, результата пока нет.";
                failed = false;
                causes.clear();
            }
            _ if failed => {
                if let Some(cause) = line
                    .strip_prefix("ERROR:")
                    .and_then(|s| s.trim().strip_prefix("caused by "))
                {
                    causes.push(cause);
                }
            }
            _ => {}
        }
    }
    std::iter::once(status)
        .chain(causes)
        .collect::<Vec<_>>()
        .join("\n")
}

pub fn report() -> io::Result<()> {
    let instances = qs(&["list", "-c", "kiroshi", "--show-dead"])?;
    let blocks = instances
        .split("\n\n")
        .filter(|s| s.trim_start().starts_with("Instance "))
        .collect::<Vec<_>>();
    let selected = blocks
        .iter()
        .rev()
        .find(|b| !b.lines().next().unwrap_or("").contains("(dead)"))
        .or_else(|| blocks.last());
    let Some(block) = selected else {
        println!("Профиль kiroshi не запущен. Сохранённых запусков не найдено.");
        return Ok(());
    };
    let header = block.trim_start().lines().next().unwrap_or("");
    let id = header
        .split_whitespace()
        .nth(1)
        .unwrap_or("")
        .trim_end_matches(':');
    let path = block
        .lines()
        .find_map(|l| l.trim().strip_prefix("Config path: "))
        .unwrap_or("неизвестен");
    println!(
        "Профиль: {path}\nЭкземпляр: {id} ({})",
        if header.contains("(dead)") {
            "завершён"
        } else {
            "запущен"
        }
    );
    match qs(&["log", "-i", id, "--rules", "*.warning=false;*.debug=false"]) {
        Ok(log) => println!("{}", load_status(&log)),
        Err(e) => println!("Не удалось прочитать журнал: {e}"),
    }
    Ok(())
}
