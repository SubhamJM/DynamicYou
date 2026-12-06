use std::{
    cell::RefCell,
    collections::HashMap,
    os::unix::process::CommandExt,
    path::PathBuf,
    rc::Rc,
    sync::{Arc, mpsc},
    thread,
    time::Duration,
};

use anyhow::Result;
use gpui::{
    App, Bounds, Context, DisplayId, MouseButton, ScrollEvent, Window, WindowBounds, WindowHandle,
    WindowKind, WindowOptions, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, rgb, size,
};

use crate::{
    Palette, child_command, command_output, intel_vulkan_only, launch,
    status::{Profile, Reading, Sampler, Status, Tone},
    sway,
};

const HEIGHT: f32 = 32.;
const TICK: Duration = Duration::from_secs(5);

#[derive(Clone)]
struct Data {
    directory: PathBuf,
    palette: Palette,
    workspaces: Arc<Vec<sway::Workspace>>,
    status: Option<Arc<Status>>,
    clock: String,
}

enum Update {
    Workspaces(Vec<sway::Workspace>),
    Status(Box<Status>, Palette, String),
    Closed,
}

struct Panels {
    data: Data,
    windows: HashMap<DisplayId, Option<WindowHandle<Bar>>>,
}

impl Panels {
    fn sync(panels: &Rc<RefCell<Self>>, cx: &mut App) {
        let displays = cx.displays();
        panels.borrow_mut().windows.retain(|id, handle| {
            if displays.iter().any(|display| display.id() == *id) {
                return true;
            }
            if let Some(handle) = handle {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            false
        });

        for display in displays {
            let id = display.id();
            let mut state = panels.borrow_mut();
            if state.windows.contains_key(&id) {
                continue;
            }
            let data = state.data.clone();
            state.windows.insert(id, None);
            drop(state);

            let options = WindowOptions {
                app_id: Some("zenith-bar".into()),
                titlebar: None,
                focus: false,
                display_id: Some(id),
                window_bounds: Some(WindowBounds::Windowed(Bounds {
                    origin: point(px(0.), px(0.)),
                    size: size(display.bounds().size.width, px(HEIGHT)),
                })),
                kind: WindowKind::LayerShell(LayerShellOptions {
                    namespace: "zenith-bar".into(),
                    anchor: Anchor::TOP | Anchor::LEFT | Anchor::RIGHT,
                    layer: Layer::Top,
                    exclusive_zone: Some(px(HEIGHT)),
                    keyboard_interactivity: KeyboardInteractivity::None,
                    ..Default::default()
                }),
                ..Default::default()
            };
            let open = cx.open_window(options, move |_, cx| cx.new(|_| Bar(data)));
            let panels = panels.clone();
            cx.spawn(async move |cx| match open.await {
                Ok(handle) => cx.update(|cx| {
                    let mut state = panels.borrow_mut();
                    if let Some(window) = state.windows.get_mut(&id) {
                        *window = Some(handle);
                        let _ = handle.update(cx, |bar, _, cx| {
                            bar.0 = state.data.clone();
                            cx.notify();
                        });
                    } else {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                }),
                Err(error) => {
                    eprintln!("Cannot open Zenith panel on {id:?}: {error:#}");
                    if intel_vulkan_only()
                        && let Ok(program) = std::env::current_exe()
                    {
                        eprintln!("Retrying the Zenith panel with default graphics drivers");
                        let error = child_command(program).arg("bar").exec();
                        eprintln!("Cannot restart the Zenith panel: {error}");
                    }
                    panels.borrow_mut().windows.remove(&id);
                }
            })
            .detach();
        }
    }

    fn update(&mut self, event: Update, cx: &mut App) {
        match event {
            Update::Workspaces(workspaces) => {
                if *self.data.workspaces == workspaces {
                    return;
                }
                self.data.workspaces = Arc::new(workspaces);
            }
            Update::Status(status, palette, clock) => {
                if self.data.status.as_deref() == Some(status.as_ref())
                    && self.data.palette == palette
                    && self.data.clock == clock
                {
                    return;
                }
                self.data.status = Some(Arc::from(status));
                self.data.palette = palette;
                self.data.clock = clock;
            }
            Update::Closed => {
                cx.quit();
                return;
            }
        }
        for handle in self.windows.values().flatten() {
            let _ = handle.update(cx, |bar, _, cx| {
                bar.0 = self.data.clone();
                cx.notify();
            });
        }
    }
}

struct Bar(Data);

#[derive(Clone, Copy)]
enum BarAction {
    Monitor,
    Night,
    Profile(Profile),
    Controls,
    Network,
    Bluetooth,
    Mute,
}

impl BarAction {
    fn invoke(self, directory: &std::path::Path) {
        let action = directory.join("action");
        match self {
            Self::Monitor => launch("kitty", &["--class", "sway-task-manager", "-e", "btop"]),
            Self::Night => launch(action, &["night-light", "toggle"]),
            Self::Profile(profile) => update_status("powerprofilesctl", ["set", profile.next()]),
            Self::Controls => launch(action, &["controls"]),
            Self::Network => launch("kitty", &["-e", "nmtui"]),
            Self::Bluetooth => launch("blueman-manager", &[]),
            Self::Mute => update_status("wpctl", ["set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]),
        }
    }
}

fn update_status<const N: usize>(program: &'static str, arguments: [&'static str; N]) {
    thread::spawn(move || {
        let _ = command_output(program, &arguments);
        sway::refresh_status();
    });
}

fn wheel(event: &ScrollEvent) -> Option<bool> {
    let y = event.delta.pixel_delta(px(30.)).y;
    (y != px(0.)).then_some(y > px(0.))
}

fn material_symbol(icon: &'static str) -> gpui::Div {
    div()
        .font_family("Material Symbols Rounded")
        .text_size(px(17.))
        .child(icon)
}

impl Bar {
    fn reading_color(&self, reading: &Reading) -> gpui::Rgba {
        let palette = self.0.palette;
        rgb(match reading.1 {
            Tone::Normal => palette.fg,
            Tone::Muted => palette.muted,
            Tone::Accent => palette.accent,
            Tone::Urgent => palette.urgent,
        })
    }

    fn module(
        &self,
        id: &'static str,
        padding: f32,
        action: BarAction,
    ) -> gpui::Stateful<gpui::Div> {
        let border = rgb(self.0.palette.border);
        let directory = self.0.directory.clone();
        div()
            .id(id)
            .flex()
            .items_center()
            .h_full()
            .px(px(padding))
            .border_l_1()
            .border_color(border)
            .flex_shrink_0()
            .cursor_pointer()
            .hover(|style| style.bg(border))
            .on_click(move |_, _, _| action.invoke(&directory))
    }

    fn vitals(&self, padding: f32, status: &Status) -> impl IntoElement {
        // Material Symbols Rounded uses memory, memory_alt and hard_drive for the three readings.
        let readings = [
            ("\u{e322}", &status.cpu),
            ("\u{f7a3}", &status.ram),
            ("\u{f80e}", &status.disk),
        ];
        self.module("vitals", padding, BarAction::Monitor)
            .aria_label(format!(
                "CPU {}, RAM {}, disk {}",
                status.cpu.0, status.ram.0, status.disk.0
            ))
            .aria_description("Open system monitor")
            .gap(px(10.))
            .children(readings.into_iter().map(|(icon, reading)| {
                div()
                    .flex()
                    .items_center()
                    .gap(px(4.))
                    .text_color(self.reading_color(reading))
                    .child(material_symbol(icon))
                    .child(reading.0.clone())
            }))
    }

    fn button(
        &self,
        padding: f32,
        id: &'static str,
        label: &Reading,
        icon: Option<&'static str>,
        action: BarAction,
    ) -> impl IntoElement {
        self.module(id, padding, action)
            .aria_label(if id == "power" {
                format!("Power profile: {}", label.0)
            } else {
                label.0.clone()
            })
            .when(matches!(action, BarAction::Profile(_)), |el| {
                el.aria_description("Click to cycle through power profiles")
            })
            .text_color(self.reading_color(label))
            .when(matches!(action, BarAction::Mute), |el| {
                el.on_scroll(|event, _, _| match wheel(event) {
                    Some(true) => update_status(
                        "wpctl",
                        ["set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", "5%+"],
                    ),
                    Some(false) => {
                        update_status("wpctl", ["set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"])
                    }
                    None => {}
                })
            })
            .when_some(icon, |el, icon| el.child(material_symbol(icon)))
            .when(icon.is_none(), |el| el.child(label.0.clone()))
    }
}

impl Render for Bar {
    fn render(&mut self, window: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
        let width = f32::from(window.viewport_size().width);
        let compact = width < 1440.;
        let narrow = width < 1080.;
        let palette = self.0.palette;
        let directory = self.0.directory.clone();
        let workspace_row = div()
            .flex()
            .h_full()
            .items_center()
            .gap(px(2.))
            .on_scroll(move |event, _, _| {
                if let Some(up) = wheel(event) {
                    launch(
                        directory.join("action"),
                        &["step", "focus", if up { "-1" } else { "1" }],
                    );
                }
            })
            .children(self.0.workspaces.iter().map(|workspace| {
                let (bg, fg) = if workspace.urgent {
                    (palette.urgent, palette.bg)
                } else if workspace.focused {
                    (palette.accent, palette.ink)
                } else if workspace.visible {
                    (palette.border, palette.fg)
                } else {
                    (palette.bg, palette.muted)
                };
                let name = workspace.name.clone();
                div()
                    .id(gpui::ElementId::Name(name.clone().into()))
                    .h(px(26.))
                    .min_w(px(24.))
                    .px(px(7.))
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .bg(rgb(bg))
                    .text_color(rgb(fg))
                    .when(!workspace.focused && !workspace.urgent, |el| {
                        el.hover(|style| style.bg(rgb(palette.border)))
                    })
                    .on_mouse_down(MouseButton::Left, move |_, _, _| {
                        let name = name.clone();
                        thread::spawn(move || {
                            if let Err(error) = sway::focus(&name) {
                                eprintln!("{error:#}");
                            }
                        });
                    })
                    .child(workspace.name.clone())
            }));

        let mut right = div()
            .absolute()
            .top_0()
            .right_0()
            .h_full()
            .flex()
            .items_center()
            .whitespace_nowrap()
            .when(compact, |el| el.text_size(px(12.)))
            .bg(rgb(palette.bg));
        if let Some(status) = &self.0.status {
            let padding = if compact { 4. } else { 6. };
            if !narrow {
                right = right.child(self.vitals(padding, status));
            }
            // Material Symbols Rounded codepoints match the iNiR vitals and profile icons.
            let profile_icon = match status.profile {
                Profile::Saver => "\u{ec1a}",       // energy_savings_leaf
                Profile::Balanced => "\u{e29c}",    // airwave
                Profile::Performance => "\u{ea05}", // local_fire_department
            };
            let items = [
                ("night", &status.night, None, BarAction::Night),
                (
                    "power",
                    &status.power,
                    Some(profile_icon),
                    BarAction::Profile(status.profile),
                ),
                ("battery", &status.battery, None, BarAction::Controls),
                ("wifi", &status.wifi, None, BarAction::Network),
                ("bluetooth", &status.bluetooth, None, BarAction::Bluetooth),
                ("sound", &status.sound, None, BarAction::Mute),
            ];
            for (id, reading, icon, action) in items {
                if (width < 860. && matches!(id, "night" | "power"))
                    || (width < 700. && id == "bluetooth")
                {
                    continue;
                }
                right = right.child(self.button(padding, id, reading, icon, action));
            }
        }

        div()
            .relative()
            .size_full()
            .overflow_hidden()
            .bg(rgb(palette.bg))
            .font_family("Readex Pro")
            .text_size(px(13.))
            .text_color(rgb(palette.fg))
            .child(
                div()
                    .size_full()
                    .flex()
                    .items_center()
                    .justify_center()
                    .child(self.0.clock.clone()),
            )
            .child(
                div()
                    .absolute()
                    .top_0()
                    .left_0()
                    .flex()
                    .items_center()
                    .h_full()
                    .bg(rgb(palette.bg))
                    .pl(px(3.))
                    .child(workspace_row),
            )
            .child(right)
    }
}

pub fn run(directory: PathBuf) -> Result<()> {
    let mut events = sway::subscribe()?;
    let (sender, receiver) = async_channel::unbounded();
    let updates = sender.clone();
    let (refresh, wait_for_refresh) = mpsc::sync_channel(1);
    thread::spawn(move || {
        while let Ok((kind, event)) = sway::receive(&mut events) {
            match kind {
                0x8000_0006 => break,
                0x8000_0007 => {
                    if event["payload"] == sway::REFRESH_TICK {
                        let _ = refresh.try_send(());
                    }
                    continue;
                }
                _ => {}
            }
            if let Ok(workspaces) = sway::workspaces()
                && updates
                    .send_blocking(Update::Workspaces(workspaces))
                    .is_err()
            {
                return;
            }
        }
        let _ = updates.send_blocking(Update::Closed);
    });

    let config = directory.clone();
    thread::spawn(move || {
        let mut sampler = Sampler::default();
        loop {
            let now = chrono::Local::now().format("%a %d  %H:%M").to_string();
            let event = Update::Status(Box::new(sampler.sample()), Palette::load(&config), now);
            if sender.send_blocking(event).is_err() {
                break;
            }
            if wait_for_refresh.recv_timeout(TICK) == Err(mpsc::RecvTimeoutError::Disconnected) {
                break;
            }
        }
    });

    let data = Data {
        palette: Palette::load(&directory),
        directory,
        status: None,
        workspaces: Arc::new(sway::workspaces().unwrap_or_default()),
        clock: String::new(),
    };
    gpui_platform::application()
        .with_quit_mode(gpui::QuitMode::Explicit)
        .run(move |cx| {
            let panels = Rc::new(RefCell::new(Panels {
                data,
                windows: HashMap::new(),
            }));
            let displays = panels.clone();
            cx.observe_displays(move |_, cx| Panels::sync(&displays, cx))
                .detach();
            Panels::sync(&panels, cx);
            cx.spawn(async move |cx| {
                while let Ok(event) = receiver.recv().await {
                    cx.update(|cx| {
                        Panels::sync(&panels, cx);
                        panels.borrow_mut().update(event, cx);
                    });
                }
            })
            .detach();
        });
    Ok(())
}
