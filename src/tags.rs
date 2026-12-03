use crate::json::{quoted, Document, Node};
use std::{
    collections::BTreeSet,
    env,
    ffi::CStr,
    io::{self, BufRead, BufReader, Write},
    os::unix::net::UnixStream,
    path::PathBuf,
    sync::mpsc,
    thread,
    time::Duration,
};

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Tag {
    pub id: i32,
    pub active: bool,
    pub count: i32,
    pub windows: Vec<String>,
    pub apps: BTreeSet<String>,
}
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Monitor {
    pub name: String,
    pub x: i32,
    pub y: i32,
    pub tags: Vec<Tag>,
}
#[derive(Default)]
struct Client {
    monitor: String,
    tags: Vec<i32>,
    name: String,
    app: String,
}
fn number(n: Node, key: &CStr) -> i32 {
    n.get(key).map(|v| v.int()).unwrap_or_default()
}
fn text(n: Node, key: &CStr) -> String {
    n.get(key).map(|v| v.text()).unwrap_or_default()
}
fn monitors(event: &str) -> Option<Vec<Monitor>> {
    let d = Document::parse(event)?;
    Some(
        d.root()
            .get(c"monitors")?
            .items()
            .map(|m| Monitor {
                name: text(m, c"name"),
                x: number(m, c"x"),
                y: number(m, c"y"),
                tags: m
                    .get(c"tags")
                    .into_iter()
                    .flat_map(Node::items)
                    .map(|t| Tag {
                        id: number(t, c"index"),
                        active: number(t, c"is_active") != 0,
                        count: number(t, c"client_count"),
                        windows: vec![],
                        apps: BTreeSet::new(),
                    })
                    .collect(),
            })
            .collect(),
    )
}
fn clients(event: &str) -> Option<Vec<Client>> {
    let d = Document::parse(event)?;
    Some(
        d.root()
            .get(c"clients")?
            .items()
            .map(|c| {
                let title = text(c, c"title");
                let app = text(c, c"appid");
                let name = match (app.as_str(), title.as_str()) {
                    ("", "") => "Окно".into(),
                    ("", _) => title,
                    (_, "") => app.clone(),
                    (a, b) if a == b => title,
                    _ => format!("{app} — {title}"),
                };
                Client {
                    monitor: text(c, c"monitor"),
                    tags: c
                        .get(c"tags")
                        .into_iter()
                        .flat_map(Node::items)
                        .map(Node::int)
                        .collect(),
                    name,
                    app,
                }
            })
            .collect(),
    )
}
fn join(monitors: &[Monitor], clients: &[Client]) -> Vec<Monitor> {
    let mut rows = monitors.to_vec();
    for c in clients {
        if let Some(m) = rows.iter_mut().find(|m| m.name == c.monitor) {
            for tag in &mut m.tags {
                if c.tags.contains(&tag.id) {
                    tag.apps.insert(c.app.clone());
                    tag.windows.push(c.name.clone());
                }
            }
        }
    }
    for m in &mut rows {
        for t in &mut m.tags {
            t.windows.sort();
        }
        // Keep the currently viewed tag, plus every tag with open clients.
        m.tags
            .retain(|tag| tag.active || tag.count > 0 || !tag.apps.is_empty());
    }
    rows
}
#[derive(Clone, Copy)]
enum Stream {
    Monitors,
    Clients,
}
impl Stream {
    fn command(self) -> &'static [u8] {
        match self {
            Self::Monitors => b"watch all-monitors\n",
            Self::Clients => b"watch all-clients\n",
        }
    }
    fn empty(self) -> &'static str {
        match self {
            Self::Monitors => r#"{"monitors":[]}"#,
            Self::Clients => r#"{"clients":[]}"#,
        }
    }
}
fn listen(path: PathBuf, kind: Stream, tx: mpsc::Sender<(Stream, String)>) {
    loop {
        if let Ok(mut socket) = UnixStream::connect(&path) {
            if socket.write_all(kind.command()).is_ok() {
                for event in BufReader::new(socket).lines() {
                    let Ok(event) = event else { break };
                    if tx.send((kind, event)).is_err() {
                        return;
                    }
                }
            }
        }
        if tx.send((kind, kind.empty().into())).is_err() {
            return;
        }
        thread::sleep(Duration::from_secs(2));
    }
}
pub fn watch(mut emit: impl FnMut(&[Monitor]) -> io::Result<()>) -> io::Result<()> {
    let path = PathBuf::from(
        env::var_os("MANGO_INSTANCE_SIGNATURE")
            .ok_or_else(|| io::Error::other("Нет сеанса Mango"))?,
    );
    let (tx, rx) = mpsc::channel();
    for kind in [Stream::Monitors, Stream::Clients] {
        let path = path.clone();
        let tx = tx.clone();
        thread::spawn(move || listen(path, kind, tx));
    }
    drop(tx);
    let (mut outputs, mut windows, mut last) = (Vec::new(), Vec::new(), None);
    for (kind, event) in rx {
        match kind {
            Stream::Monitors => {
                let Some(value) = monitors(&event) else {
                    continue;
                };
                outputs = value
            }
            Stream::Clients => {
                let Some(value) = clients(&event) else {
                    continue;
                };
                windows = value
            }
        }
        let rows = join(&outputs, &windows);
        if last.as_ref() != Some(&rows) {
            emit(&rows)?;
            last = Some(rows);
        }
    }
    Ok(())
}
pub fn json(rows: &[Monitor]) -> String {
    let outputs = rows
        .iter()
        .map(|m| {
            let tags = m
                .tags
                .iter()
                .map(|t| {
                    let names = t
                        .windows
                        .iter()
                        .map(|s| quoted(s))
                        .collect::<Vec<_>>()
                        .join(",");
                    let apps = t
                        .apps
                        .iter()
                        .map(|s| quoted(s))
                        .collect::<Vec<_>>()
                        .join(",");
                    format!(
                        r#"{{"id":{},"active":{},"count":{},"windows":[{}],"apps":[{}]}}"#,
                        t.id, t.active, t.count, names, apps
                    )
                })
                .collect::<Vec<_>>()
                .join(",");
            format!(r#"{{"name":{},"tags":[{}]}}"#, quoted(&m.name), tags)
        })
        .collect::<Vec<_>>()
        .join(",");
    format!("[{outputs}]")
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn active_and_occupied_tags_with_one_icon_per_application() {
        let ms=monitors(r#"{"monitors":[{"name":"A","tags":[{"index":1,"is_active":true},{"index":2},{"index":3,"is_active":true}]}]}"#).unwrap();
        let cs=clients(r#"{"clients":[{"monitor":"A","tags":[1,2],"appid":"kitty","title":"one"},{"monitor":"A","tags":[1],"appid":"kitty","title":"two"},{"monitor":"A","tags":[1],"appid":"firefox"}]}"#).unwrap();
        let rows = join(&ms, &cs);
        let tags = &rows[0].tags;
        assert_eq!(tags.iter().map(|t| t.id).collect::<Vec<_>>(), [1, 2, 3]);
        assert_eq!(
            tags[0].apps.iter().map(String::as_str).collect::<Vec<_>>(),
            ["firefox", "kitty"]
        );
        assert_eq!(
            tags[1].apps.iter().map(String::as_str).collect::<Vec<_>>(),
            ["kitty"]
        );
        assert_eq!(tags[0].windows.len(), 3);
        assert!(tags[2].apps.is_empty());
    }
    #[test]
    fn multiple_tags_and_monitors() {
        let ms=monitors(r#"{"monitors":[{"name":"eDP","tags":[{"index":1,"is_active":true},{"index":2,"is_active":true}]},{"name":"HDMI","tags":[{"index":1}]}]}"#).unwrap();
        let cs=clients(r#"{"clients":[{"monitor":"HDMI","tags":[1],"appid":"kitty"},{"monitor":"eDP","tags":[1,2],"title":"a\"b"}]}"#).unwrap();
        let rows = join(&ms, &cs);
        for t in &rows[0].tags {
            assert!(t.active);
            assert_eq!(t.windows, ["a\"b"]);
        }
        assert_eq!(rows[1].tags.len(), 1);
        assert_eq!(rows[1].tags[0].id, 1);
        assert_eq!(rows[0].tags.len(), 2);
        assert!(rows[0].tags[0].apps.contains(""));
        assert!(Document::parse(&json(&rows)).is_some());
        assert!(join(&ms, &[])[0].tags[0].windows.is_empty());
    }
}
