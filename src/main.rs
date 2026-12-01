use std::io::{self, BufRead, Write};

struct Parser<'a> {
    rest: &'a str,
}

impl Parser<'_> {
    fn take(&mut self, token: char) -> bool {
        if let Some(rest) = self.rest.trim_start().strip_prefix(token) {
            self.rest = rest;
            true
        } else {
            false
        }
    }

    fn sum(&mut self) -> Option<f64> {
        let mut value = self.product()?;
        loop {
            if self.take('+') {
                value += self.product()?;
            } else if self.take('-') {
                value -= self.product()?;
            } else {
                return Some(value);
            }
        }
    }

    fn product(&mut self) -> Option<f64> {
        let mut value = self.atom()?;
        loop {
            if self.take('*') {
                value *= self.atom()?;
            } else if self.take('/') {
                value /= self.atom()?;
            } else {
                return Some(value);
            }
        }
    }

    fn atom(&mut self) -> Option<f64> {
        if self.take('-') {
            return Some(-self.atom()?);
        }
        if self.take('+') {
            return self.atom();
        }
        if self.take('(') {
            let value = self.sum()?;
            return self.take(')').then_some(value);
        }
        let text = self.rest.trim_start();
        let length = text
            .bytes()
            .take_while(|b| b.is_ascii_digit() || matches!(b, b'.' | b','))
            .count();
        let value = text[..length].replace(',', ".").parse().ok()?;
        self.rest = &text[length..];
        Some(value)
    }
}

fn calculate(query: &str) -> Option<String> {
    if query.len() > 256 || !query.contains(['+', '-', '*', '/']) {
        return None;
    }
    let mut parser = Parser { rest: query };
    let value = parser.sum()?;
    if !value.is_finite() || !parser.rest.trim().is_empty() {
        return None;
    }
    // Round floating-point noise in the displayed result.
    let rounded: f64 = format!("{value:.14e}").parse().ok()?;
    Some(if rounded == 0.0 {
        "0".into()
    } else {
        rounded.to_string()
    })
}

fn main() -> io::Result<()> {
    let mut output = io::BufWriter::new(io::stdout().lock());
    for line in io::stdin().lock().lines() {
        let query = line?;
        // Echo the expression so the launcher can discard outdated responses.
        if let Some(result) = calculate(&query) {
            writeln!(output, "{query}\t{result}")?;
            output.flush()?;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::calculate;

    #[test]
    fn arithmetic() {
        for (query, answer) in [
            ("2+2", "4"),
            ("2+3*4", "14"),
            ("(2+3)*4", "20"),
            ("1,5 / -2", "-0.75"),
            ("0.1+0.2", "0.3"),
            ("8/4/2", "1"),
        ] {
            assert_eq!(calculate(query).as_deref(), Some(answer));
        }
    }

    #[test]
    fn ignore_non_results() {
        for query in [
            "firefox", ">2+2", "0/0", "2/0", "2+", "(2+2", "2+2apps", "2048", "1 2+3",
        ] {
            assert_eq!(calculate(query), None);
        }
        assert_eq!(calculate(&"-".repeat(5000)), None);
    }
}
