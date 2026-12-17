use serde::{Deserialize, Serialize};

#[derive(Default, Serialize, Deserialize, Clone, Debug)]
#[serde(default)]
pub struct Package {
    pub id: String,
    pub name: String,
    pub source: String,
    pub version: String,
    pub description: String,
    pub repo: String,
    pub scope: String,
    pub installed: bool,
}

impl Package {
    pub fn new(source: &str, id: &str, version: &str) -> Self {
        Self {
            source: source.into(),
            id: id.into(),
            name: id.into(),
            version: version.into(),
            ..Default::default()
        }
    }
}

#[derive(Deserialize, Debug, Default)]
#[serde(default)]
pub struct Request {
    pub action: String,
    pub package: Package,
    pub helper: String,
    pub query: String,
}
