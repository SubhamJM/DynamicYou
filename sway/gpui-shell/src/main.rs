mod app_icons;
mod bar;
mod battery_menu;
mod bluetooth_menu;
mod clock_menu;
mod control_center;
mod media_menu;
mod menu;
mod power_menu;
mod preview;
mod resources_menu;
mod status;
mod sway;
mod wifi_menu;

use std::{
    env, fs,
    path::PathBuf,
    process::{Command, Stdio},
};

use anyhow::{Context as _, Result};
use gpui::{App, Bounds, Pixels, WindowBounds, WindowOptions, size};

fn main() -> Result<()> {
    let directory = env::var_os("ZENITH_SWAY_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            let config = env::var_os("XDG_CONFIG_HOME")
                .map(PathBuf::from)
                .unwrap_or_else(|| {
                    PathBuf::from(env::var_os("HOME").expect("HOME")).join(".config")
                });
            config.join("sway")
        });

    let arguments: Vec<_> = env::args().skip(1).collect();
    let bar = arguments.first().is_some_and(|argument| argument == "bar");
    let _lock = if let Some(path) = env::var_os("ZENITH_LOCK_FILE").map(PathBuf::from) {
        let file = fs::OpenOptions::new()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .open(&path)
            .with_context(|| format!("open {}", path.display()))?;
        match file.try_lock() {
            Ok(()) => {}
            Err(std::fs::TryLockError::WouldBlock) if bar => return Ok(()),
            Err(std::fs::TryLockError::WouldBlock) => std::process::exit(1),
            Err(error) => return Err(error).context("lock the Zenith instance"),
        }
        if !bar {
            fs::write(
                path.with_extension("pid"),
                format!("{}\n", std::process::id()),
            )?;
        }
        Some(file)
    } else {
        None
    };
    if bar {
        return bar::run(directory);
    }

    let menu = menu::MenuRequest::parse(&arguments, &directory)?;
    menu::run(menu, Palette::load(&directory), &arguments).context("Zenith menu")
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) struct Palette {
    pub(crate) bg: u32,
    pub(crate) fg: u32,
    pub(crate) accent: u32,
    pub(crate) muted: u32,
    pub(crate) border: u32,
    pub(crate) urgent: u32,
    pub(crate) ink: u32,
}

impl Palette {
    fn load(directory: &std::path::Path) -> Self {
        let mut palette = Self {
            bg: 0x14111b,
            fg: 0xeee7f5,
            accent: 0xad96d6,
            muted: 0xbcb0c9,
            border: 0x494057,
            urgent: 0xffb4ab,
            ink: 0x101014,
        };
        let contents = fs::read_to_string(directory.join("palette.conf")).unwrap_or_default();
        for line in contents.lines() {
            let mut fields = line.split_whitespace();
            let (Some("set"), Some(role), Some(color)) =
                (fields.next(), fields.next(), fields.next())
            else {
                continue;
            };
            let Some(color) = color
                .strip_prefix('#')
                .filter(|color| color.len() == 6)
                .and_then(|color| u32::from_str_radix(color, 16).ok())
            else {
                continue;
            };
            let target = match role {
                "$theme_bg" => &mut palette.bg,
                "$theme_fg" => &mut palette.fg,
                "$theme_accent" => &mut palette.accent,
                "$theme_muted" => &mut palette.muted,
                "$theme_border" => &mut palette.border,
                "$theme_urgent" => &mut palette.urgent,
                "$theme_ink" => &mut palette.ink,
                _ => continue,
            };
            *target = color;
        }
        palette
    }
}

fn window_options(cx: &App, width: Pixels, height: Pixels) -> WindowOptions {
    WindowOptions {
        app_id: Some("zenith-menu".into()),
        titlebar: None,
        window_bounds: Some(WindowBounds::Windowed(Bounds::centered(
            None,
            size(width, height),
            cx,
        ))),
        is_resizable: false,
        ..WindowOptions::default()
    }
}

const GRAPHICS_OVERRIDES: [&str; 3] = [
    "ZENITH_VULKAN_ONLY",
    "VK_DRIVER_FILES",
    "__EGL_VENDOR_LIBRARY_FILENAMES",
];

fn intel_vulkan_only() -> bool {
    env::var_os(GRAPHICS_OVERRIDES[0]).is_some()
}

fn child_command(program: impl AsRef<std::ffi::OsStr>) -> Command {
    let mut command = Command::new(program);
    if intel_vulkan_only() {
        for setting in GRAPHICS_OVERRIDES {
            command.env_remove(setting);
        }
    }
    command
}

fn command_output(program: &str, arguments: &[&str]) -> Option<String> {
    let output = child_command(program)
        .args(arguments)
        .stderr(Stdio::null())
        .output()
        .ok()?;
    output
        .status
        .success()
        .then(|| String::from_utf8_lossy(&output.stdout).trim().to_owned())
}

fn launch(program: impl AsRef<std::ffi::OsStr>, arguments: &[&str]) {
    let program = program.as_ref().to_owned();
    let result = child_command(&program)
        .args(arguments)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
    match result {
        Ok(mut child) => {
            std::thread::spawn(move || {
                let _ = child.wait();
            });
        }
        Err(error) => eprintln!("Cannot launch {}: {error}", program.to_string_lossy()),
    }
}
