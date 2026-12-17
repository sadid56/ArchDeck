use super::{read, run};
use anyhow::Result;
use serde::{Deserialize, Serialize};

use walkdir::WalkDir;

pub fn orphans() -> Result<Vec<String>> {
    Ok(read("pacman", &["-Qtdq"], &[1])?
        .lines()
        .map(String::from)
        .collect())
}
pub fn config_files() -> (Vec<String>, usize) {
    let mut skipped = 0;
    let configs = WalkDir::new("/etc")
        .into_iter()
        .filter_map(|r| r.map_err(|_| skipped += 1).ok())
        .filter(|e| {
            e.file_type().is_file()
                && matches!(
                    e.path().extension().and_then(|x| x.to_str()),
                    Some("pacnew" | "pacsave")
                )
        })
        .map(|e| e.path().display().to_string())
        .collect();
    (configs, skipped)
}
#[derive(Deserialize)]
struct Rss {
    channel: Channel,
}
#[derive(Deserialize)]
struct Channel {
    item: Vec<News>,
}
#[derive(Deserialize, Serialize)]
pub struct News {
    title: String,
    link: String,
}
pub fn news() -> Result<Vec<News>> {
    let feed = run(
        "curl",
        &[
            "-fsS",
            "--max-time",
            "15",
            "https://archlinux.org/feeds/news/",
        ],
    )?;
    Ok(quick_xml::de::from_str::<Rss>(&feed)?
        .channel
        .item
        .into_iter()
        .filter(|item| item.link.starts_with("https://archlinux.org/news/"))
        .take(5)
        .collect())
}
pub fn security() -> String {
    ["firewalld", "ufw"]
        .iter()
        .map(|service| {
            format!(
                "{service} service: {}",
                run(
                    "systemctl",
                    &[
                        "show",
                        service,
                        "--property=ActiveState,LoadState",
                        "--value"
                    ]
                )
                .unwrap_or_else(|e| e.to_string())
                .trim()
            )
        })
        .collect::<Vec<_>>()
        .join("\n")
}
