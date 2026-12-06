use std::{
    collections::{HashMap, HashSet, VecDeque},
    env, fs,
    path::{Path, PathBuf},
    sync::Arc,
};

use gio::prelude::*;
use gpui::{AnyElement, App, Asset, ObjectFit, Window, div, img, prelude::*, px, rgb};

const ICON_SIZE: u16 = 20;
const FALLBACK_GLYPH: &str = "\u{e5c3}";
const SUPPORTED_EXTENSIONS: [&str; 5] = ["svg", "png", "webp", "jpg", "jpeg"];

#[derive(Clone, Hash)]
pub enum AppIcon {
    File(PathBuf),
    Themed(Vec<String>),
}

impl AppIcon {
    pub fn from_app(app: &gio::AppInfo) -> Option<Self> {
        let icon = app.icon()?;
        if let Some(file) = icon.downcast_ref::<gio::FileIcon>() {
            return file.file().path().map(Self::File);
        }
        let names = icon.downcast_ref::<gio::ThemedIcon>()?.names();
        let names: Vec<String> = names.into_iter().map(|name| name.to_string()).collect();
        if let [single] = names.as_slice() {
            let path = Path::new(single);
            if path.is_absolute() {
                return Some(Self::File(path.to_path_buf()));
            }
        }
        (!names.is_empty()).then_some(Self::Themed(names))
    }
}

#[derive(Clone)]
pub struct ThemeChain {
    search_dirs: Vec<IconDir>,
    pixmap_dirs: Vec<PathBuf>,
}

#[derive(Clone)]
struct IconDir {
    path: PathBuf,
    size: u16,
    min_size: u16,
    max_size: u16,
    threshold: u16,
    scale: u16,
    dir_type: DirType,
    symbolic: bool,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum DirType {
    Fixed,
    Scalable,
    Threshold,
}

impl ThemeChain {
    pub fn load() -> Arc<Self> {
        let mut bases = Vec::new();
        if let Some(data_home) = env::var_os("XDG_DATA_HOME")
            .map(PathBuf::from)
            .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))
        {
            bases.push(data_home.join("icons"));
        }
        if let Some(home) = env::var_os("HOME") {
            bases.push(PathBuf::from(home).join(".icons"));
        }
        let data_dirs =
            env::var("XDG_DATA_DIRS").unwrap_or_else(|_| "/usr/local/share:/usr/share".into());
        for dir in env::split_paths(&data_dirs) {
            bases.push(dir.join("icons"));
        }

        let mut pixmap_dirs = Vec::new();
        if let Some(data_home) = env::var_os("XDG_DATA_HOME")
            .map(PathBuf::from)
            .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))
        {
            pixmap_dirs.push(data_home.join("pixmaps"));
        }
        for dir in env::split_paths(&data_dirs) {
            pixmap_dirs.push(dir.join("pixmaps"));
        }

        let primary = default_theme_name();
        let mut ordered_themes = Vec::new();
        let mut seen_themes = HashSet::new();
        let mut queue = VecDeque::new();
        if let Some(theme) = primary {
            queue.push_back(theme);
        }
        queue.push_back("hicolor".into());

        let mut search_dirs = Vec::new();
        while let Some(theme_name) = queue.pop_front() {
            if !seen_themes.insert(theme_name.clone()) {
                continue;
            }
            ordered_themes.push(theme_name.clone());

            let mut inherits = Vec::new();
            let mut dirs_meta = Vec::new();
            for base in &bases {
                let index_path = base.join(&theme_name).join("index.theme");
                if index_path.is_file() {
                    let (parsed_inherits, parsed_dirs) = parse_index_theme(&index_path);
                    inherits = parsed_inherits;
                    dirs_meta = parsed_dirs;
                    break;
                }
            }
            for parent in inherits {
                if !seen_themes.contains(&parent) {
                    queue.push_back(parent);
                }
            }

            if dirs_meta.is_empty() {
                continue;
            }

            for base in &bases {
                let theme_root = base.join(&theme_name);
                if !theme_root.is_dir() {
                    continue;
                }
                for meta in &dirs_meta {
                    let full = theme_root.join(&meta.rel);
                    if full.is_dir() {
                        search_dirs.push(IconDir {
                            path: full,
                            size: meta.size,
                            min_size: meta.min_size,
                            max_size: meta.max_size,
                            threshold: meta.threshold,
                            scale: meta.scale,
                            dir_type: meta.dir_type,
                            symbolic: meta.symbolic,
                        });
                    }
                }
            }
        }

        Arc::new(Self {
            search_dirs,
            pixmap_dirs,
        })
    }

    fn find(&self, names: &[String], target_size: u16, scale: u16) -> Option<PathBuf> {
        // Explicit path passed through ThemedIcon (e.g. from .desktop Icon=/path/to/file.svg)
        for name in names {
            let path = Path::new(name);
            if path.is_absolute() && is_supported_file(path) {
                return Some(path.to_path_buf());
            }
        }

        let desired = target_size.saturating_mul(scale.max(1));

        // Sort candidate directories once per lookup scale using a lightweight score:
        // (symbolic_penalty, exact_match_rank, size_distance, scale_mismatch, index_order)
        let mut ranked: Vec<(usize, (u8, u8, u16, u8))> = self
            .search_dirs
            .iter()
            .enumerate()
            .map(|(idx, dir)| {
                let symbolic_penalty = u8::from(dir.symbolic);
                let exact = dir.matches(target_size, scale);
                let match_rank = if exact { 0 } else { 1 };
                let dist = dir.distance(desired);
                let scale_mismatch = u8::from(dir.scale != scale);
                (idx, (symbolic_penalty, match_rank, dist, scale_mismatch))
            })
            .collect();
        ranked.sort_by(|(idx_a, key_a), (idx_b, key_b)| key_a.cmp(key_b).then(idx_a.cmp(idx_b)));

        for name in names {
            let stem = name.trim();
            if stem.is_empty() {
                continue;
            }
            for &(idx, _) in &ranked {
                let dir = &self.search_dirs[idx];
                if let Some(found) = lookup_in_dir(&dir.path, stem) {
                    return Some(found);
                }
            }
            for pixmap_dir in &self.pixmap_dirs {
                if let Some(found) = lookup_in_dir(pixmap_dir, stem) {
                    return Some(found);
                }
            }
        }
        None
    }
}

impl IconDir {
    fn matches(&self, size: u16, scale: u16) -> bool {
        if self.scale != scale {
            return false;
        }
        match self.dir_type {
            DirType::Fixed => self.size == size,
            DirType::Scalable => size >= self.min_size && size <= self.max_size,
            DirType::Threshold => size.abs_diff(self.size) <= self.threshold,
        }
    }

    fn distance(&self, desired_scaled: u16) -> u16 {
        let eff_min = self.min_size.saturating_mul(self.scale);
        let eff_max = self.max_size.saturating_mul(self.scale);
        let eff_size = self.size.saturating_mul(self.scale);
        match self.dir_type {
            DirType::Scalable => {
                if desired_scaled < eff_min {
                    eff_min - desired_scaled
                } else if desired_scaled > eff_max {
                    desired_scaled - eff_max
                } else {
                    0
                }
            }
            DirType::Threshold => {
                let thresh = self.threshold.saturating_mul(self.scale);
                if desired_scaled.abs_diff(eff_size) <= thresh {
                    0
                } else {
                    desired_scaled.abs_diff(eff_size)
                }
            }
            DirType::Fixed => eff_size.abs_diff(desired_scaled),
        }
    }
}

struct ParsedDir {
    rel: String,
    size: u16,
    min_size: u16,
    max_size: u16,
    threshold: u16,
    scale: u16,
    dir_type: DirType,
    symbolic: bool,
}

fn parse_index_theme(path: &Path) -> (Vec<String>, Vec<ParsedDir>) {
    let Ok(contents) = fs::read_to_string(path) else {
        return (Vec::new(), Vec::new());
    };
    let mut section = String::new();
    let mut inherits = Vec::new();
    let mut dir_order = Vec::new();
    let mut sections: HashMap<String, HashMap<String, String>> = HashMap::new();

    for raw in contents.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if line.starts_with('[') && line.ends_with(']') {
            section = line[1..line.len() - 1].trim().to_owned();
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };
        let key = key.trim();
        let value = value.trim();
        if section == "Icon Theme" {
            match key {
                "Inherits" => {
                    inherits.extend(
                        value
                            .split(',')
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned),
                    );
                }
                "Directories" | "ScaledDirectories" => {
                    dir_order.extend(
                        value
                            .split(',')
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned),
                    );
                }
                _ => {}
            }
        } else if !section.is_empty() {
            sections
                .entry(section.clone())
                .or_default()
                .insert(key.to_owned(), value.to_owned());
        }
    }

    let mut seen_dirs = HashSet::new();
    let mut parsed_dirs = Vec::new();
    for rel in dir_order {
        if !seen_dirs.insert(rel.clone()) {
            continue;
        }
        let Some(props) = sections.get(&rel) else {
            continue;
        };
        let Some(size) = props.get("Size").and_then(|s| s.parse::<u16>().ok()) else {
            continue;
        };
        let scale = props
            .get("Scale")
            .and_then(|s| s.parse::<u16>().ok())
            .filter(|&s| s >= 1)
            .unwrap_or(1);
        let dir_type = match props.get("Type").map(String::as_str) {
            Some("Scalable") => DirType::Scalable,
            Some("Fixed") => DirType::Fixed,
            _ => DirType::Threshold,
        };
        let min_size = props
            .get("MinSize")
            .and_then(|s| s.parse::<u16>().ok())
            .unwrap_or(size);
        let max_size = props
            .get("MaxSize")
            .and_then(|s| s.parse::<u16>().ok())
            .unwrap_or(size);
        let threshold = props
            .get("Threshold")
            .and_then(|s| s.parse::<u16>().ok())
            .unwrap_or(2);
        let symbolic =
            rel.contains("symbolic") || rel.ends_with("/panel") || rel.ends_with("/animations");
        parsed_dirs.push(ParsedDir {
            rel,
            size,
            min_size,
            max_size,
            threshold,
            scale,
            dir_type,
            symbolic,
        });
    }
    (inherits, parsed_dirs)
}

fn default_theme_name() -> Option<String> {
    let config_dir = env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))?;
    for (rel, section, key) in [
        ("gtk-3.0/settings.ini", "Settings", "gtk-icon-theme-name"),
        ("gtk-4.0/settings.ini", "Settings", "gtk-icon-theme-name"),
        ("kdeglobals", "Icons", "Theme"),
    ] {
        if let Some(value) = read_ini_value(&config_dir.join(rel), section, key) {
            return Some(value);
        }
    }
    None
}

fn read_ini_value(path: &Path, target_section: &str, target_key: &str) -> Option<String> {
    let contents = fs::read_to_string(path).ok()?;
    let mut section = String::new();
    for raw in contents.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') || line.starts_with(';') {
            continue;
        }
        if line.starts_with('[') && line.ends_with(']') {
            section = line[1..line.len() - 1].trim().to_owned();
            continue;
        }
        if section == target_section
            && let Some((key, value)) = line.split_once('=')
            && key.trim() == target_key
        {
            let value = value.trim();
            if !value.is_empty() {
                return Some(value.to_owned());
            }
        }
    }
    None
}

fn lookup_in_dir(dir: &Path, name: &str) -> Option<PathBuf> {
    let direct = dir.join(name);
    if is_supported_file(&direct) {
        return Some(direct);
    }
    for ext in SUPPORTED_EXTENSIONS {
        let candidate = dir.join(format!("{name}.{ext}"));
        if candidate.is_file() {
            return Some(candidate);
        }
    }
    None
}

fn is_supported_file(path: &Path) -> bool {
    path.is_file()
        && path
            .extension()
            .and_then(|ext| ext.to_str())
            .is_some_and(|ext| {
                SUPPORTED_EXTENSIONS
                    .iter()
                    .any(|supported| ext.eq_ignore_ascii_case(supported))
            })
}

#[derive(Clone)]
struct IconRequest {
    icon: AppIcon,
    theme: Arc<ThemeChain>,
    scale: u16,
}

impl std::hash::Hash for IconRequest {
    fn hash<H: std::hash::Hasher>(&self, state: &mut H) {
        self.icon.hash(state);
        self.scale.hash(state);
    }
}

struct IconPath;

impl Asset for IconPath {
    type Source = IconRequest;
    type Output = Option<PathBuf>;

    fn load(
        source: Self::Source,
        _: &mut App,
    ) -> impl Future<Output = Self::Output> + Send + 'static {
        async move {
            match source.icon {
                AppIcon::File(path) => is_supported_file(&path).then_some(path),
                AppIcon::Themed(names) => source.theme.find(&names, ICON_SIZE, source.scale),
            }
        }
    }
}

fn fallback_icon(color: u32) -> AnyElement {
    div()
        .size(px(f32::from(ICON_SIZE)))
        .flex()
        .items_center()
        .justify_center()
        .font_family("Material Symbols Rounded")
        .text_size(px(18.))
        .line_height(px(f32::from(ICON_SIZE)))
        .text_color(rgb(color))
        .child(FALLBACK_GLYPH)
        .into_any_element()
}

pub fn render(
    icon: Option<&AppIcon>,
    theme: Option<&Arc<ThemeChain>>,
    fallback_color: u32,
    window: &mut Window,
    cx: &mut App,
) -> AnyElement {
    let path = icon.zip(theme).and_then(|(icon, theme)| {
        let request = IconRequest {
            icon: icon.clone(),
            theme: Arc::clone(theme),
            scale: window.scale_factor().ceil().max(1.) as u16,
        };
        window.use_asset::<IconPath>(&request, cx).flatten()
    });
    div()
        .size(px(f32::from(ICON_SIZE)))
        .flex_shrink_0()
        .flex()
        .items_center()
        .justify_center()
        .child(path.map_or_else(
            || fallback_icon(fallback_color),
            |path| {
                img(path)
                    .size(px(f32::from(ICON_SIZE)))
                    .object_fit(ObjectFit::Contain)
                    .with_loading(move || fallback_icon(fallback_color))
                    .with_fallback(move || fallback_icon(fallback_color))
                    .into_any_element()
            },
        ))
        .into_any_element()
}
