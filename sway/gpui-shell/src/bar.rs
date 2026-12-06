use std::{
    cell::RefCell,
    collections::HashMap,
    io::{BufRead, BufReader},
    os::unix::process::CommandExt,
    path::PathBuf,
    process::Stdio,
    rc::{Rc, Weak},
    sync::{Arc, mpsc},
    thread,
    time::Duration,
};

use anyhow::Result;
use gpui::{
    App, Bounds, Context, DisplayId, FontWeight, MouseButton, ScrollEvent, Window,
    WindowBackgroundAppearance, WindowBounds, WindowHandle, WindowKind, WindowOptions, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, rgb, size,
};

use crate::{
    Palette,
    battery_menu::BatteryMenu,
    bluetooth_menu::BluetoothMenu,
    child_command,
    clock_menu::ClockMenu,
    command_output,
    control_center::ControlCenter,
    intel_vulkan_only, launch,
    media_menu::MediaMenu,
    power_menu::PowerMenu,
    resources_menu::ResourcesMenu,
    status::{Media, Reading, Sampler, Status, Tone, media_now, parse_media},
    sway,
    wifi_menu::WifiMenu,
};

const HEIGHT: f32 = 40.;
const TICK: Duration = Duration::from_secs(5);

#[derive(Clone)]
struct Data {
    directory: PathBuf,
    palette: Palette,
    workspaces: Arc<Vec<sway::Workspace>>,
    status: Option<Arc<Status>>,
    media: Option<Arc<Media>>,
    clock: String,
}

enum Update {
    Workspaces(Vec<sway::Workspace>),
    Status(Box<Status>, Palette, String),
    Media(Option<Media>),
    TogglePower,
    Closed,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum PopoutKind {
    ControlCenter,
    Wifi,
    Bluetooth,
    Media,
    Clock,
    Resources,
    Power,
    Battery,
}

enum Popout {
    ControlCenter(Option<WindowHandle<ControlCenter>>),
    Wifi(Option<WindowHandle<WifiMenu>>),
    Bluetooth(Option<WindowHandle<BluetoothMenu>>),
    Media(Option<WindowHandle<MediaMenu>>),
    Clock(Option<WindowHandle<ClockMenu>>),
    Resources(Option<WindowHandle<ResourcesMenu>>),
    Power(Option<WindowHandle<PowerMenu>>),
    Battery(Option<WindowHandle<BatteryMenu>>),
}

impl Popout {
    fn kind(&self) -> PopoutKind {
        match self {
            Self::ControlCenter(_) => PopoutKind::ControlCenter,
            Self::Wifi(_) => PopoutKind::Wifi,
            Self::Bluetooth(_) => PopoutKind::Bluetooth,
            Self::Media(_) => PopoutKind::Media,
            Self::Clock(_) => PopoutKind::Clock,
            Self::Resources(_) => PopoutKind::Resources,
            Self::Power(_) => PopoutKind::Power,
            Self::Battery(_) => PopoutKind::Battery,
        }
    }
}

struct PopoutBackdrop {
    on_dismiss: Rc<dyn Fn(&mut App)>,
}

impl Render for PopoutBackdrop {
    fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
        let on_left = self.on_dismiss.clone();
        let on_right = self.on_dismiss.clone();
        div()
            .id("popout-backdrop")
            .size_full()
            .on_mouse_down(MouseButton::Left, move |_, _, cx| on_left(cx))
            .on_mouse_down(MouseButton::Right, move |_, _, cx| on_right(cx))
    }
}

struct Panels {
    data: Data,
    windows: HashMap<DisplayId, Option<WindowHandle<Bar>>>,
    next_popout_id: u64,
    popout: Option<(u64, DisplayId, Popout)>,
    backdrop: Option<WindowHandle<PopoutBackdrop>>,
}

impl Panels {
    fn notify_bars(&self, cx: &mut App) {
        let open_kind = self.popout.as_ref().map(|(_, _, p)| p.kind());
        for handle in self.windows.values().flatten() {
            let _ = handle.update(cx, |bar, _, cx| {
                bar.data = self.data.clone();
                bar.control_center_open = matches!(open_kind, Some(PopoutKind::ControlCenter));
                bar.wifi_open = matches!(open_kind, Some(PopoutKind::Wifi));
                bar.bluetooth_open = matches!(open_kind, Some(PopoutKind::Bluetooth));
                bar.media_open = matches!(open_kind, Some(PopoutKind::Media));
                bar.clock_open = matches!(open_kind, Some(PopoutKind::Clock));
                bar.resources_open = matches!(open_kind, Some(PopoutKind::Resources));
                bar.power_open = matches!(open_kind, Some(PopoutKind::Power));
                bar.battery_open = matches!(open_kind, Some(PopoutKind::Battery));
                cx.notify();
            });
        }
    }

    fn close_popout_matching(panels: &Rc<RefCell<Self>>, expected_id: Option<u64>, cx: &mut App) {
        let (popout, backdrop) = {
            let mut state = panels.borrow_mut();
            if let Some(id) = expected_id
                && !state
                    .popout
                    .as_ref()
                    .is_some_and(|(cur_id, _, _)| *cur_id == id)
            {
                return;
            }
            (state.popout.take(), state.backdrop.take())
        };
        if let Some(handle) = backdrop {
            let _ = handle.update(cx, |_, window, _| window.remove_window());
        }
        let Some((_, _, popout)) = popout else {
            return;
        };
        match popout {
            Popout::ControlCenter(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            Popout::Wifi(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            Popout::Bluetooth(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            Popout::Media(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            Popout::Clock(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            Popout::Resources(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            Popout::Power(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            Popout::Battery(Some(handle)) => {
                let _ = handle.update(cx, |_, window, _| window.remove_window());
            }
            _ => {}
        }
        panels.borrow().notify_bars(cx);
    }

    fn close_popout(panels: &Rc<RefCell<Self>>, cx: &mut App) {
        Self::close_popout_matching(panels, None, cx);
    }

    fn defer_close(weak: Weak<RefCell<Self>>, cx: &mut Context<Bar>) {
        cx.spawn(async move |_, cx| {
            let _ = cx.update(|cx| {
                if let Some(panels) = weak.upgrade() {
                    Self::close_popout(&panels, cx);
                }
            });
        })
        .detach();
    }

    fn defer_toggle(
        weak: Weak<RefCell<Self>>,
        display_id: DisplayId,
        kind: PopoutKind,
        cx: &mut Context<Bar>,
    ) {
        cx.spawn(async move |_, cx| {
            let _ = cx.update(|cx| {
                if let Some(panels) = weak.upgrade() {
                    Self::toggle_popout(&panels, display_id, kind, cx);
                }
            });
        })
        .detach();
    }

    fn toggle_popout(
        panels: &Rc<RefCell<Self>>,
        display_id: DisplayId,
        kind: PopoutKind,
        cx: &mut App,
    ) {
        let same_open = panels
            .borrow()
            .popout
            .as_ref()
            .is_some_and(|(_, id, p)| *id == display_id && p.kind() == kind);
        Self::close_popout(panels, cx);
        if same_open {
            return;
        }
        sway::refresh_status();
        let initial = match kind {
            PopoutKind::ControlCenter => Popout::ControlCenter(None),
            PopoutKind::Wifi => Popout::Wifi(None),
            PopoutKind::Bluetooth => Popout::Bluetooth(None),
            PopoutKind::Media => Popout::Media(None),
            PopoutKind::Clock => Popout::Clock(None),
            PopoutKind::Resources => Popout::Resources(None),
            PopoutKind::Power => Popout::Power(None),
            PopoutKind::Battery => Popout::Battery(None),
        };
        let (popout_id, directory, palette, status) = {
            let mut state = panels.borrow_mut();
            state.next_popout_id += 1;
            let popout_id = state.next_popout_id;
            state.popout = Some((popout_id, display_id, initial));
            state.notify_bars(cx);
            (
                popout_id,
                state.data.directory.clone(),
                state.data.palette,
                state.data.status.as_deref().cloned(),
            )
        };
        let weak_backdrop_panels = Rc::downgrade(panels);
        let on_dismiss: Rc<dyn Fn(&mut App)> = Rc::new(move |cx| {
            if let Some(panels) = weak_backdrop_panels.upgrade() {
                Panels::close_popout_matching(&panels, Some(popout_id), cx);
            }
        });
        if let Some(display) = cx.displays().into_iter().find(|d| d.id() == display_id) {
            let backdrop_options = WindowOptions {
                app_id: Some("zenith-popout-backdrop".into()),
                titlebar: None,
                focus: false,
                display_id: Some(display_id),
                window_background: WindowBackgroundAppearance::Transparent,
                window_bounds: Some(WindowBounds::Windowed(Bounds {
                    origin: point(px(0.), px(0.)),
                    size: size(
                        display.bounds().size.width,
                        display.bounds().size.height - px(HEIGHT),
                    ),
                })),
                kind: WindowKind::LayerShell(LayerShellOptions {
                    namespace: "zenith-popout-backdrop".into(),
                    anchor: Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT,
                    layer: Layer::Top,
                    exclusive_zone: Some(px(-1.)),
                    exclusive_edge: None,
                    margin: None,
                    keyboard_interactivity: KeyboardInteractivity::None,
                }),
                ..Default::default()
            };
            let open_backdrop = cx.open_window(backdrop_options, move |_, cx| {
                cx.new(|_| PopoutBackdrop { on_dismiss })
            });
            let panels_backdrop = panels.clone();
            cx.spawn(async move |cx| match open_backdrop.await {
                Ok(handle) => {
                    let _ = cx.update(|cx| {
                        let mut state = panels_backdrop.borrow_mut();
                        if state
                            .popout
                            .as_ref()
                            .is_some_and(|(id, _, _)| *id == popout_id)
                        {
                            state.backdrop = Some(handle);
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    });
                }
                Err(error) => {
                    eprintln!("Cannot open Zenith popout backdrop on {display_id:?}: {error:#}");
                }
            })
            .detach();
        }
        let weak_panels = Rc::downgrade(panels);
        let on_close: Rc<dyn Fn(&mut Window, &mut App)> = Rc::new(move |window, cx| {
            window.remove_window();
            if let Some(panels) = weak_panels.upgrade() {
                Panels::close_popout_matching(&panels, Some(popout_id), cx);
            }
        });
        let weak_panels_wifi = Rc::downgrade(panels);
        let on_open_wifi: Rc<dyn Fn(&mut App)> = Rc::new(move |cx| {
            if let Some(panels) = weak_panels_wifi.upgrade() {
                Panels::toggle_popout(&panels, display_id, PopoutKind::Wifi, cx);
            }
        });
        let weak_panels_bt = Rc::downgrade(panels);
        let on_open_bluetooth: Rc<dyn Fn(&mut App)> = Rc::new(move |cx| {
            if let Some(panels) = weak_panels_bt.upgrade() {
                Panels::toggle_popout(&panels, display_id, PopoutKind::Bluetooth, cx);
            }
        });
        let panels_ref = panels.clone();
        match kind {
            PopoutKind::ControlCenter => {
                let options = ControlCenter::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| {
                        ControlCenter::new(
                            directory,
                            palette,
                            status,
                            on_open_wifi,
                            on_open_bluetooth,
                            on_close,
                            window,
                            cx,
                        )
                    })
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::ControlCenter(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::ControlCenter(Some(handle))));
                            let data = state.data.clone();
                            let _ = handle.update(cx, |cc, _, cx| {
                                cc.palette = data.palette;
                                cc.status = data.status.as_deref().cloned();
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith control center on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
            PopoutKind::Wifi => {
                let options = WifiMenu::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| WifiMenu::new(palette, on_close, window, cx))
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::Wifi(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::Wifi(Some(handle))));
                            let palette = state.data.palette;
                            let _ = handle.update(cx, |wifi, _, cx| {
                                wifi.palette = palette;
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith Wi-Fi menu on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
            PopoutKind::Bluetooth => {
                let options = BluetoothMenu::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| BluetoothMenu::new(palette, on_close, window, cx))
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::Bluetooth(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::Bluetooth(Some(handle))));
                            let palette = state.data.palette;
                            let _ = handle.update(cx, |bt, _, cx| {
                                bt.palette = palette;
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith Bluetooth menu on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
            PopoutKind::Media => {
                let options = MediaMenu::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| MediaMenu::new(palette, on_close, window, cx))
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::Media(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::Media(Some(handle))));
                            let palette = state.data.palette;
                            let _ = handle.update(cx, |media, _, cx| {
                                media.palette = palette;
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith media menu on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
            PopoutKind::Clock => {
                let options = ClockMenu::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| ClockMenu::new(palette, on_close, window, cx))
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::Clock(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::Clock(Some(handle))));
                            let palette = state.data.palette;
                            let _ = handle.update(cx, |clock, _, cx| {
                                clock.palette = palette;
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith clock menu on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
            PopoutKind::Resources => {
                let options = ResourcesMenu::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| ResourcesMenu::new(palette, on_close, window, cx))
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::Resources(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::Resources(Some(handle))));
                            let palette = state.data.palette;
                            let _ = handle.update(cx, |res, _, cx| {
                                res.palette = palette;
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith resources menu on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
            PopoutKind::Power => {
                let options = PowerMenu::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| PowerMenu::new(directory, palette, on_close, window, cx))
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::Power(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::Power(Some(handle))));
                            let palette = state.data.palette;
                            let _ = handle.update(cx, |power, _, cx| {
                                power.palette = palette;
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith power menu on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
            PopoutKind::Battery => {
                let options = BatteryMenu::window_options(display_id);
                let open = cx.open_window(options, move |window, cx| {
                    cx.new(|cx| BatteryMenu::new(palette, on_close, window, cx))
                });
                cx.spawn(async move |cx| match open.await {
                    Ok(handle) => cx.update(|cx| {
                        let mut state = panels_ref.borrow_mut();
                        if matches!(
                            &state.popout,
                            Some((cur_id, id, Popout::Battery(None)))
                                if *cur_id == popout_id && *id == display_id
                        ) {
                            state.popout =
                                Some((popout_id, display_id, Popout::Battery(Some(handle))));
                            let palette = state.data.palette;
                            let _ = handle.update(cx, |bat, _, cx| {
                                bat.palette = palette;
                                cx.notify();
                            });
                        } else {
                            let _ = handle.update(cx, |_, window, _| window.remove_window());
                        }
                    }),
                    Err(error) => {
                        eprintln!("Cannot open Zenith battery menu on {display_id:?}: {error:#}");
                        cx.update(|cx| {
                            Self::close_popout_matching(&panels_ref, Some(popout_id), cx)
                        });
                    }
                })
                .detach();
            }
        }
    }

    fn sync(panels: &Rc<RefCell<Self>>, cx: &mut App) {
        let displays = cx.displays();
        let mut popout_removed = false;
        {
            let mut state = panels.borrow_mut();
            state.windows.retain(|id, handle| {
                if displays.iter().any(|display| display.id() == *id) {
                    return true;
                }
                if let Some(handle) = handle {
                    let _ = handle.update(cx, |_, window, _| window.remove_window());
                }
                false
            });
            if let Some((_, pop_id, popout)) = &state.popout
                && !displays.iter().any(|display| display.id() == *pop_id)
            {
                match popout {
                    Popout::ControlCenter(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    Popout::Wifi(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    Popout::Bluetooth(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    Popout::Media(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    Popout::Clock(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    Popout::Resources(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    Popout::Power(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    Popout::Battery(Some(handle)) => {
                        let _ = handle.update(cx, |_, window, _| window.remove_window());
                    }
                    _ => {}
                }
                if let Some(handle) = state.backdrop.take() {
                    let _ = handle.update(cx, |_, window, _| window.remove_window());
                }
                state.popout = None;
                popout_removed = true;
            }
        }
        if popout_removed {
            panels.borrow().notify_bars(cx);
        }

        for display in displays {
            let id = display.id();
            let mut state = panels.borrow_mut();
            if state.windows.contains_key(&id) {
                continue;
            }
            let data = state.data.clone();
            let open_kind = state.popout.as_ref().map(|(_, _, p)| p.kind());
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
            let weak_panels = Rc::downgrade(panels);
            let open = cx.open_window(options, move |_, cx| {
                cx.new(|_| Bar {
                    data,
                    display_id: id,
                    panels: weak_panels,
                    control_center_open: matches!(open_kind, Some(PopoutKind::ControlCenter)),
                    wifi_open: matches!(open_kind, Some(PopoutKind::Wifi)),
                    bluetooth_open: matches!(open_kind, Some(PopoutKind::Bluetooth)),
                    media_open: matches!(open_kind, Some(PopoutKind::Media)),
                    clock_open: matches!(open_kind, Some(PopoutKind::Clock)),
                    resources_open: matches!(open_kind, Some(PopoutKind::Resources)),
                    power_open: matches!(open_kind, Some(PopoutKind::Power)),
                    battery_open: matches!(open_kind, Some(PopoutKind::Battery)),
                })
            });
            let panels = panels.clone();
            cx.spawn(async move |cx| match open.await {
                Ok(handle) => cx.update(|cx| {
                    let mut state = panels.borrow_mut();
                    let open_kind = state.popout.as_ref().map(|(_, _, p)| p.kind());
                    if let Some(window) = state.windows.get_mut(&id) {
                        *window = Some(handle);
                        let _ = handle.update(cx, |bar, _, cx| {
                            bar.data = state.data.clone();
                            bar.control_center_open =
                                matches!(open_kind, Some(PopoutKind::ControlCenter));
                            bar.wifi_open = matches!(open_kind, Some(PopoutKind::Wifi));
                            bar.bluetooth_open = matches!(open_kind, Some(PopoutKind::Bluetooth));
                            bar.media_open = matches!(open_kind, Some(PopoutKind::Media));
                            bar.clock_open = matches!(open_kind, Some(PopoutKind::Clock));
                            bar.resources_open = matches!(open_kind, Some(PopoutKind::Resources));
                            bar.power_open = matches!(open_kind, Some(PopoutKind::Power));
                            bar.battery_open = matches!(open_kind, Some(PopoutKind::Battery));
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
            Update::Media(media) => {
                if self.data.media.as_deref() == media.as_ref() {
                    return;
                }
                self.data.media = media.map(Arc::from);
            }
            Update::TogglePower => return,
            Update::Closed => {
                cx.quit();
                return;
            }
        }
        self.notify_bars(cx);
        match self.popout.as_ref().map(|(_, _, p)| p) {
            Some(Popout::ControlCenter(Some(handle))) => {
                let status = self.data.status.as_deref().cloned();
                let palette = self.data.palette;
                let _ = handle.update(cx, |cc, _, cx| {
                    cc.status = status;
                    cc.palette = palette;
                    cx.notify();
                });
            }
            Some(Popout::Wifi(Some(handle))) => {
                let palette = self.data.palette;
                let _ = handle.update(cx, |wifi, _, cx| {
                    wifi.palette = palette;
                    cx.notify();
                });
            }
            Some(Popout::Bluetooth(Some(handle))) => {
                let palette = self.data.palette;
                let _ = handle.update(cx, |bt, _, cx| {
                    bt.palette = palette;
                    cx.notify();
                });
            }
            Some(Popout::Media(Some(handle))) => {
                let palette = self.data.palette;
                let _ = handle.update(cx, |media, _, cx| {
                    media.palette = palette;
                    cx.notify();
                });
            }
            Some(Popout::Clock(Some(handle))) => {
                let palette = self.data.palette;
                let _ = handle.update(cx, |clock, _, cx| {
                    clock.palette = palette;
                    cx.notify();
                });
            }
            Some(Popout::Resources(Some(handle))) => {
                let palette = self.data.palette;
                let _ = handle.update(cx, |res, _, cx| {
                    res.palette = palette;
                    cx.notify();
                });
            }
            Some(Popout::Power(Some(handle))) => {
                let palette = self.data.palette;
                let _ = handle.update(cx, |power, _, cx| {
                    power.palette = palette;
                    cx.notify();
                });
            }
            Some(Popout::Battery(Some(handle))) => {
                let palette = self.data.palette;
                let _ = handle.update(cx, |bat, _, cx| {
                    bat.palette = palette;
                    cx.notify();
                });
            }
            _ => {}
        }
    }
}

struct Bar {
    data: Data,
    display_id: DisplayId,
    panels: Weak<RefCell<Panels>>,
    control_center_open: bool,
    wifi_open: bool,
    bluetooth_open: bool,
    media_open: bool,
    clock_open: bool,
    resources_open: bool,
    power_open: bool,
    battery_open: bool,
}

#[derive(Clone, Copy)]
enum BarAction {
    Monitor,
    MediaToggle,
}

impl BarAction {
    fn invoke(self, _directory: &std::path::Path) {
        match self {
            Self::Monitor => launch("kitty", &["--class", "sway-task-manager", "-e", "btop"]),
            Self::MediaToggle => launch("playerctl", &["play-pause"]),
        }
    }
}

fn wheel(event: &ScrollEvent) -> Option<bool> {
    let y = event.delta.pixel_delta(px(30.)).y;
    (y != px(0.)).then_some(y > px(0.))
}

fn material_symbol(icon: &'static str, icon_size: f32) -> gpui::Div {
    div()
        .font_family("Material Symbols Rounded")
        .text_size(px(icon_size))
        .line_height(px(icon_size))
        .flex()
        .items_center()
        .justify_center()
        .child(icon)
}

impl Bar {
    fn reading_color(&self, reading: &Reading) -> gpui::Rgba {
        let palette = self.data.palette;
        rgb(match reading.tone {
            Tone::Normal => palette.fg,
            Tone::Muted => palette.muted,
            Tone::Accent => palette.accent,
            Tone::Urgent => palette.urgent,
        })
    }

    fn reading(&self, reading: &Reading, icon_size: f32) -> gpui::Div {
        div()
            .flex()
            .items_center()
            .gap(px(5.))
            .text_color(self.reading_color(reading))
            .child(material_symbol(reading.icon, icon_size))
            .when_some(reading.value.clone(), |el, value| el.child(value))
    }

    fn vitals(
        &self,
        padding: f32,
        gap: f32,
        icon_size: f32,
        status: &Status,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let palette = self.data.palette;
        let open = self.resources_open;
        let display_id = self.display_id;
        let weak_panels = self.panels.clone();
        let directory = self.data.directory.clone();
        div()
            .id("vitals")
            .flex()
            .items_center()
            .h_full()
            .px(px(padding))
            .gap(px(gap))
            .border_l_1()
            .border_color(rgb(palette.border))
            .flex_shrink_0()
            .cursor_pointer()
            .aria_label(format!(
                "{}, {}, {}",
                status.cpu.label, status.ram.label, status.disk.label
            ))
            .aria_description("Left click opens system resources; right click opens btop")
            .when(open, |el| el.bg(rgb(palette.border)))
            .when(pointer_in_bar, |el| {
                el.hover(|style| style.bg(rgb(palette.border)))
            })
            .on_click(cx.listener(move |_, _, _, cx| {
                Panels::defer_toggle(weak_panels.clone(), display_id, PopoutKind::Resources, cx);
            }))
            .on_mouse_down(MouseButton::Right, move |_, _, _| {
                BarAction::Monitor.invoke(&directory);
            })
            .children(
                [&status.cpu, &status.ram, &status.disk]
                    .into_iter()
                    .map(|reading| self.reading(reading, icon_size)),
            )
    }

    fn popout_reading_button(
        &self,
        id: &'static str,
        description: &'static str,
        kind: PopoutKind,
        open: bool,
        padding: f32,
        icon_size: f32,
        reading: &Reading,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let palette = self.data.palette;
        let display_id = self.display_id;
        let weak_panels = self.panels.clone();
        div()
            .id(id)
            .flex()
            .items_center()
            .h_full()
            .px(px(padding))
            .border_l_1()
            .border_color(rgb(palette.border))
            .flex_shrink_0()
            .cursor_pointer()
            .aria_label(reading.label.clone())
            .aria_description(description)
            .when(open, |el| el.bg(rgb(palette.border)))
            .when(pointer_in_bar, |el| {
                el.hover(|style| style.bg(rgb(palette.border)))
            })
            .on_click(cx.listener(move |_, _, _, cx| {
                Panels::defer_toggle(weak_panels.clone(), display_id, kind, cx);
            }))
            .child(self.reading(reading, icon_size))
    }

    fn active_flags(
        &self,
        padding: f32,
        icon_size: f32,
        status: &Status,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> Option<impl IntoElement> {
        let palette = self.data.palette;
        let action_path = self
            .data
            .directory
            .join("action")
            .to_string_lossy()
            .into_owned();
        let flags: Vec<(
            &'static str,
            &'static str,
            &'static str,
            &'static str,
            u32,
            String,
            Vec<String>,
        )> = [
            status.keep_awake.then(|| {
                (
                    "flag-keep-awake",
                    "Keep awake active",
                    "Click to disable Keep Awake",
                    "\u{efef}",
                    palette.accent,
                    action_path.clone(),
                    vec!["keep-awake".into(), "off".into()],
                )
            }),
            status.dnd.then(|| {
                (
                    "flag-dnd",
                    "Do Not Disturb active",
                    "Click to disable Do Not Disturb",
                    "\u{e7f6}",
                    palette.accent,
                    "makoctl".into(),
                    vec!["mode".into(), "-t".into(), "do-not-disturb".into()],
                )
            }),
            status.muted.then(|| {
                (
                    "flag-muted",
                    "Audio muted",
                    "Click to unmute",
                    "\u{e04f}",
                    palette.urgent,
                    "wpctl".into(),
                    vec!["set-mute".into(), "@DEFAULT_AUDIO_SINK@".into(), "0".into()],
                )
            }),
        ]
        .into_iter()
        .flatten()
        .collect();

        if flags.is_empty() {
            return None;
        }
        let weak_panels = self.panels.clone();
        Some(
            div()
                .id("bar-active-flags")
                .flex()
                .items_center()
                .h_full()
                .px(px(padding.max(4.) - 2.))
                .gap(px(2.))
                .border_l_1()
                .border_color(rgb(palette.border))
                .flex_shrink_0()
                .children(flags.into_iter().map(
                    |(id, label, desc, icon, color, program, args)| {
                        let panels = weak_panels.clone();
                        div()
                            .id(id)
                            .size(px(26.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .cursor_pointer()
                            .aria_label(label)
                            .aria_description(desc)
                            .text_color(rgb(color))
                            .when(pointer_in_bar, |el| el.hover(|s| s.bg(rgb(palette.border))))
                            .on_click(cx.listener(move |_, _, _, cx| {
                                Panels::defer_close(panels.clone(), cx);
                                let program = program.clone();
                                let args = args.clone();
                                thread::spawn(move || {
                                    let refs: Vec<&str> = args.iter().map(String::as_str).collect();
                                    let _ = command_output(&program, &refs);
                                    sway::refresh_status();
                                });
                            }))
                            .child(material_symbol(icon, icon_size))
                    },
                )),
        )
    }

    fn battery_button(
        &self,
        padding: f32,
        icon_size: f32,
        reading: &Reading,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        self.popout_reading_button(
            "battery",
            "Opens battery details",
            PopoutKind::Battery,
            self.battery_open,
            padding,
            icon_size,
            reading,
            pointer_in_bar,
            cx,
        )
    }

    fn control_center_button(
        &self,
        padding: f32,
        icon_size: f32,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let palette = self.data.palette;
        let open = self.control_center_open;
        let display_id = self.display_id;
        let weak_panels = self.panels.clone();
        div()
            .id("control-center-toggle")
            .flex()
            .items_center()
            .h_full()
            .px(px(padding))
            .border_l_1()
            .border_color(rgb(palette.border))
            .flex_shrink_0()
            .cursor_pointer()
            .aria_label(if open {
                "Close control center"
            } else {
                "Open control center"
            })
            .aria_description("Opens control center popout")
            .text_color(rgb(if open { palette.accent } else { palette.fg }))
            .when(open, |el| el.bg(rgb(palette.border)))
            .when(pointer_in_bar, |el| {
                el.hover(|style| style.bg(rgb(palette.border)))
            })
            .on_click(cx.listener(move |_, _, _, cx| {
                Panels::defer_toggle(
                    weak_panels.clone(),
                    display_id,
                    PopoutKind::ControlCenter,
                    cx,
                );
            }))
            .child(material_symbol("\u{e429}", icon_size))
    }

    fn wifi_button(
        &self,
        padding: f32,
        icon_size: f32,
        reading: &Reading,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        self.popout_reading_button(
            "wifi",
            "Opens Wi-Fi dropdown",
            PopoutKind::Wifi,
            self.wifi_open,
            padding,
            icon_size,
            reading,
            pointer_in_bar,
            cx,
        )
    }

    fn bluetooth_button(
        &self,
        padding: f32,
        icon_size: f32,
        reading: &Reading,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        self.popout_reading_button(
            "bluetooth",
            "Opens Bluetooth dropdown",
            PopoutKind::Bluetooth,
            self.bluetooth_open,
            padding,
            icon_size,
            reading,
            pointer_in_bar,
            cx,
        )
    }

    fn media_chip(
        &self,
        media: &Media,
        max_width: f32,
        icon_size: f32,
        pointer_in_bar: bool,
        cx: &mut Context<Self>,
    ) -> impl IntoElement {
        let palette = self.data.palette;
        let open = self.media_open;
        let display_id = self.display_id;
        let weak_panels = self.panels.clone();
        let icon = if media.playing {
            "\u{e405}"
        } else {
            "\u{e034}"
        };
        let icon_color = if media.playing {
            palette.accent
        } else {
            palette.muted
        };
        let text_color = if media.playing {
            palette.fg
        } else {
            palette.muted
        };
        div()
            .id("media-now")
            .flex()
            .items_center()
            .h_full()
            .max_w(px(max_width))
            .px(px(10.))
            .border_l_1()
            .border_color(rgb(palette.border))
            .gap(px(6.))
            .cursor_pointer()
            .aria_label(media.text.clone())
            .aria_description("Left click opens media popout; right click toggles playback")
            .when(open, |el| el.bg(rgb(palette.border)))
            .when(pointer_in_bar, |el| {
                el.hover(|style| style.bg(rgb(palette.border)))
            })
            .on_click(cx.listener(move |_, _, _, cx| {
                Panels::defer_toggle(weak_panels.clone(), display_id, PopoutKind::Media, cx);
            }))
            .on_mouse_down(MouseButton::Right, move |_, _, _| {
                BarAction::MediaToggle.invoke(std::path::Path::new(""));
            })
            .child(
                div()
                    .flex_shrink_0()
                    .text_color(rgb(icon_color))
                    .child(material_symbol(icon, icon_size)),
            )
            .child(
                div()
                    .min_w_0()
                    .truncate()
                    .text_color(rgb(text_color))
                    .child(media.text.clone()),
            )
    }
}

impl Render for Bar {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let width = f32::from(window.viewport_size().width);
        // On Wayland a surface leave keeps GPUI's last in-surface hit position.
        let pointer_in_bar = window.is_window_hovered();
        let compact = width < 1440.;
        let narrow = width < 1080.;
        let icon_size = if compact { 18. } else { 20. };
        let text_size = if compact { 13. } else { 14. };
        let palette = self.data.palette;
        let directory = self.data.directory.clone();
        let workspace_row = div()
            .flex()
            .h_full()
            .items_center()
            .gap(px(3.))
            .on_scroll(move |event, _, _| {
                if let Some(up) = wheel(event) {
                    launch(
                        directory.join("action"),
                        &["step", "focus", if up { "-1" } else { "1" }],
                    );
                }
            })
            .children(self.data.workspaces.iter().map(|workspace| {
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
                    .h(px(if compact { 28. } else { 30. }))
                    .min_w(px(if compact { 28. } else { 30. }))
                    .px(px(if compact { 8. } else { 9. }))
                    .flex()
                    .items_center()
                    .justify_center()
                    .font_weight(FontWeight::MEDIUM)
                    .cursor_pointer()
                    .bg(rgb(bg))
                    .text_color(rgb(fg))
                    .when(
                        pointer_in_bar && !workspace.focused && !workspace.urgent,
                        |el| el.hover(|style| style.bg(rgb(palette.border))),
                    )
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

        let workspace_width = self.data.workspaces.len() as f32 * 33. + 16.;
        let media_max_w =
            (width * 0.5 - 95. - workspace_width).clamp(120., if compact { 220. } else { 340. });

        let mut right = div()
            .absolute()
            .top_0()
            .right_0()
            .h_full()
            .flex()
            .items_center()
            .whitespace_nowrap()
            .text_size(px(text_size))
            .bg(rgb(palette.bg));
        if let Some(status) = &self.data.status {
            let padding = if compact { 5. } else { 7. };
            if !narrow {
                right = right.child(self.vitals(
                    padding,
                    if compact { 9. } else { 11. },
                    icon_size,
                    status,
                    pointer_in_bar,
                    cx,
                ));
            }
            right = right
                .child(self.battery_button(padding, icon_size, &status.battery, pointer_in_bar, cx))
                .child(self.wifi_button(padding, icon_size, &status.wifi, pointer_in_bar, cx));
            if width >= 660. {
                right = right.child(self.bluetooth_button(
                    padding,
                    icon_size,
                    &status.bluetooth,
                    pointer_in_bar,
                    cx,
                ));
            }
            if let Some(flags) = self.active_flags(padding, icon_size, status, pointer_in_bar, cx) {
                right = right.child(flags);
            }
            if width >= 780. {
                right =
                    right.child(self.control_center_button(padding, icon_size, pointer_in_bar, cx));
            }
        }
        let display_id = self.display_id;
        let weak_clock_panels = self.panels.clone();
        let clock_open = self.clock_open;
        let weak_power_panels = self.panels.clone();
        let power_open = self.power_open;
        right = right.child(
            div()
                .id("power-menu")
                .flex()
                .items_center()
                .h_full()
                .px(px(10.))
                .border_l_1()
                .border_color(rgb(palette.border))
                .flex_shrink_0()
                .cursor_pointer()
                .aria_label("Open power menu")
                .text_color(rgb(palette.accent))
                .when(power_open, |el| el.bg(rgb(palette.border)))
                .when(pointer_in_bar, |el| {
                    el.hover(|style| style.bg(rgb(palette.border)))
                })
                .on_click(cx.listener(move |_, _, _, cx| {
                    Panels::defer_toggle(
                        weak_power_panels.clone(),
                        display_id,
                        PopoutKind::Power,
                        cx,
                    );
                }))
                .child(material_symbol("\u{e8ac}", icon_size)),
        );

        div()
            .relative()
            .size_full()
            .overflow_hidden()
            .bg(rgb(palette.bg))
            .font_family("Readex Pro")
            .text_size(px(text_size))
            .text_color(rgb(palette.fg))
            .child(
                div()
                    .size_full()
                    .flex()
                    .items_center()
                    .justify_center()
                    .child(
                        div()
                            .id("clock-toggle")
                            .h_full()
                            .px(px(12.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .font_weight(FontWeight::MEDIUM)
                            .cursor_pointer()
                            .when(clock_open, |el| el.bg(rgb(palette.border)))
                            .when(pointer_in_bar, |el| {
                                el.hover(|style| style.bg(rgb(palette.border)))
                            })
                            .on_click(cx.listener(move |_, _, _, cx| {
                                Panels::defer_toggle(
                                    weak_clock_panels.clone(),
                                    display_id,
                                    PopoutKind::Clock,
                                    cx,
                                );
                            }))
                            .child(self.data.clock.clone()),
                    ),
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
                    .pl(px(5.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .h_full()
                            .pr(px(6.))
                            .child(workspace_row),
                    )
                    .when(width >= 900., |el| {
                        el.when_some(self.data.media.as_ref(), |el, media| {
                            el.child(self.media_chip(
                                media,
                                media_max_w,
                                icon_size,
                                pointer_in_bar,
                                cx,
                            ))
                        })
                    }),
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
                    } else if event["payload"] == sway::POWER_TICK {
                        let _ = updates.send_blocking(Update::TogglePower);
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
    let media_sender = sender.clone();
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

    thread::spawn(move || {
        loop {
            let _ = media_sender.send_blocking(Update::Media(media_now()));
            let Ok(mut child) = child_command("playerctl")
                .args([
                    "-F",
                    "metadata",
                    "--format",
                    "{{status}}\t{{artist}}\t{{title}}",
                ])
                .stdout(Stdio::piped())
                .stderr(Stdio::null())
                .spawn()
            else {
                thread::sleep(Duration::from_secs(5));
                continue;
            };
            if let Some(stdout) = child.stdout.take() {
                for line in BufReader::new(stdout).lines().map_while(Result::ok) {
                    if media_sender
                        .send_blocking(Update::Media(parse_media(&line)))
                        .is_err()
                    {
                        let _ = child.kill();
                        return;
                    }
                }
            }
            let _ = child.wait();
            if media_sender
                .send_blocking(Update::Media(media_now()))
                .is_err()
            {
                return;
            }
            thread::sleep(Duration::from_secs(2));
        }
    });

    let data = Data {
        palette: Palette::load(&directory),
        directory,
        status: None,
        media: media_now().map(Arc::from),
        workspaces: Arc::new(sway::workspaces().unwrap_or_default()),
        clock: String::new(),
    };
    gpui_platform::application()
        .with_quit_mode(gpui::QuitMode::Explicit)
        .run(move |cx| {
            let panels = Rc::new(RefCell::new(Panels {
                data,
                windows: HashMap::new(),
                next_popout_id: 0,
                popout: None,
                backdrop: None,
            }));
            let displays = panels.clone();
            cx.observe_displays(move |_, cx| Panels::sync(&displays, cx))
                .detach();
            Panels::sync(&panels, cx);
            cx.spawn(async move |cx| {
                while let Ok(event) = receiver.recv().await {
                    cx.update(|cx| {
                        Panels::sync(&panels, cx);
                        if matches!(event, Update::TogglePower) {
                            let target = panels.borrow().windows.keys().next().copied();
                            if let Some(display_id) = target {
                                Panels::toggle_popout(&panels, display_id, PopoutKind::Power, cx);
                            }
                        } else {
                            panels.borrow_mut().update(event, cx);
                        }
                    });
                }
            })
            .detach();
        });
    Ok(())
}
