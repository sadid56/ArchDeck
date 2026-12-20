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
    #[serde(skip_deserializing, skip_serializing_if = "Vec::is_empty")]
    pub alternatives: Vec<Package>,
    pub installed_from: String,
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

#[derive(Deserialize, Debug, Default)]
#[serde(default)]
pub struct PageRequest {
    pub action: String,
    pub source: String,
    pub helper: String,
    pub query: String,
    pub page: usize,
    pub page_size: usize,
    pub flatpak: bool,
    pub preference: String,
    pub separate_sources: bool,
    pub identify: bool,
}

#[derive(Serialize, Debug)]
pub struct PageResponse {
    pub items: Vec<Package>,
    pub warnings: Vec<String>,
    pub total: usize,
    pub page: usize,
    pub total_pages: usize,
}
