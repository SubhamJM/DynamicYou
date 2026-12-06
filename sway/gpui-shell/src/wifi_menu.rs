use std::{
    collections::{HashMap, HashSet},
    process::Command,
    rc::Rc,
};

use gpui::{
    App, Bounds, Context, DisplayId, FocusHandle, FontWeight, KeyDownEvent, MouseButton, Window,
    WindowBounds, WindowKind, WindowOptions, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, rgb, size,
};

use crate::{Palette, sway};

pub const WIDTH: f32 = 316.;
pub const HEIGHT: f32 = 160.;

#[derive(Clone)]
pub struct WifiNetwork {
    pub ssid: String,
    pub signal: u8,
    pub secured: bool,
    pub connected: bool,
    pub saved: bool,
}

#[derive(Clone, Default)]
pub struct WifiState {
    pub radio_enabled: bool,
    pub device: Option<String>,
    pub networks: Vec<WifiNetwork>,
}

pub struct WifiMenu {
    pub palette: Palette,
    focus: FocusHandle,
    last_height: f32,
    state: WifiState,
    loading: bool,
    busy_message: Option<String>,
    error_message: Option<String>,
    prompt_ssid: Option<String>,
    password: String,
    show_password: bool,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl WifiMenu {
    pub fn new(
        palette: Palette,
        on_close: Rc<dyn Fn(&mut Window, &mut App)>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> Self {
        let focus = cx.focus_handle();
        focus.focus(window, cx);
        let mut menu = Self {
            palette,
            focus,
            last_height: HEIGHT,
            state: WifiState::default(),
            loading: true,
            busy_message: None,
            error_message: None,
            prompt_ssid: None,
            password: String::new(),
            show_password: false,
            on_close,
        };
        menu.refresh(false, cx);
        menu
    }

    pub fn window_options(display_id: DisplayId) -> WindowOptions {
        WindowOptions {
            app_id: Some("zenith-wifi-menu".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-wifi-menu".into(),
                anchor: Anchor::TOP | Anchor::RIGHT,
                layer: Layer::Overlay,
                exclusive_zone: None,
                exclusive_edge: None,
                margin: Some((px(6.), px(68.), px(0.), px(0.))),
                keyboard_interactivity: KeyboardInteractivity::OnDemand,
            }),
            ..Default::default()
        }
    }

    fn close(&self, window: &mut Window, cx: &mut App) {
        (self.on_close)(window, cx);
    }

    fn refresh(&mut self, rescan: bool, cx: &mut Context<Self>) {
        self.loading = true;
        if rescan {
            self.busy_message = Some("Scanning networks…".into());
        }
        cx.notify();
        cx.spawn(async move |this, cx| {
            let state = cx
                .background_executor()
                .spawn(async move { query_wifi(rescan) })
                .await;
            let _ = this.update(cx, |view, cx| {
                let need_rescan = !rescan && state.radio_enabled && state.networks.len() <= 1;
                view.state = state;
                view.loading = false;
                if rescan {
                    view.busy_message = None;
                }
                cx.notify();
                if need_rescan {
                    view.refresh(true, cx);
                }
            });
        })
        .detach();
    }

    fn run_wifi_task(
        &mut self,
        status_text: impl Into<String>,
        cx: &mut Context<Self>,
        task: impl FnOnce() -> Result<(), String> + Send + 'static,
    ) {
        self.busy_message = Some(status_text.into());
        self.error_message = None;
        cx.notify();
        cx.spawn(async move |this, cx| {
            let outcome = cx
                .background_executor()
                .spawn(async move {
                    let result = task();
                    sway::refresh_status();
                    let next_state = query_wifi(false);
                    (result, next_state)
                })
                .await;
            let _ = this.update(cx, |view, cx| {
                view.busy_message = None;
                match outcome.0 {
                    Ok(()) => {
                        view.error_message = None;
                        view.prompt_ssid = None;
                        view.password.clear();
                    }
                    Err(err) => {
                        view.error_message = Some(err);
                    }
                }
                view.state = outcome.1;
                view.loading = false;
                cx.notify();
            });
        })
        .detach();
    }

    fn toggle_radio(&mut self, cx: &mut Context<Self>) {
        let target = if self.state.radio_enabled {
            "off"
        } else {
            "on"
        };
        self.prompt_ssid = None;
        self.password.clear();
        self.run_wifi_task(
            if target == "on" {
                "Turning Wi-Fi on…"
            } else {
                "Turning Wi-Fi off…"
            },
            cx,
            move || run_nmcli(&["radio", "wifi", target]),
        );
    }

    fn connect_saved_or_open(&mut self, network: &WifiNetwork, cx: &mut Context<Self>) {
        let ssid = network.ssid.clone();
        let saved = network.saved;
        self.prompt_ssid = None;
        self.password.clear();
        self.run_wifi_task(format!("Connecting to {ssid}…"), cx, move || {
            if saved && run_nmcli(&["connection", "up", "id", &ssid]).is_ok() {
                return Ok(());
            }
            run_nmcli(&["dev", "wifi", "connect", &ssid])
        });
    }

    fn submit_password(&mut self, cx: &mut Context<Self>) {
        let Some(ssid) = self.prompt_ssid.clone() else {
            return;
        };
        let password = self.password.clone();
        if password.is_empty() {
            self.error_message = Some("Enter a password first".into());
            cx.notify();
            return;
        }
        self.run_wifi_task(format!("Connecting to {ssid}…"), cx, move || {
            run_nmcli(&["dev", "wifi", "connect", &ssid, "password", &password])
        });
    }

    fn disconnect_active(&mut self, cx: &mut Context<Self>) {
        let device = self.state.device.clone();
        let active_ssid = self
            .state
            .networks
            .iter()
            .find(|n| n.connected)
            .map(|n| n.ssid.clone());
        self.run_wifi_task("Disconnecting…", cx, move || {
            if let Some(dev) = device {
                return run_nmcli(&["device", "disconnect", &dev]);
            }
            if let Some(ssid) = active_ssid {
                return run_nmcli(&["connection", "down", "id", &ssid]);
            }
            Err("No active Wi-Fi connection".into())
        });
    }

    fn forget_network(&mut self, ssid: String, cx: &mut Context<Self>) {
        self.run_wifi_task(format!("Forgetting {ssid}…"), cx, move || {
            run_nmcli(&["connection", "delete", "id", &ssid])
        });
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        let key = event.keystroke.key.as_str();
        if self.prompt_ssid.is_some() {
            match key {
                "escape" => {
                    self.prompt_ssid = None;
                    self.password.clear();
                    self.error_message = None;
                    cx.notify();
                }
                "enter" => self.submit_password(cx),
                "backspace" => {
                    self.password.pop();
                    cx.notify();
                }
                "v" if event.keystroke.modifiers.control => {
                    if let Some(item) = cx.read_from_clipboard()
                        && let Some(text) = item.text()
                    {
                        self.password.push_str(text.trim_end_matches(['\r', '\n']));
                        cx.notify();
                    }
                }
                _ => {
                    if !event.keystroke.modifiers.control
                        && !event.keystroke.modifiers.alt
                        && !event.keystroke.modifiers.platform
                        && let Some(ch) = &event.keystroke.key_char
                        && !ch.chars().any(char::is_control)
                    {
                        self.password.push_str(ch);
                        cx.notify();
                    }
                }
            }
            return;
        }
        if key == "escape" {
            self.close(window, cx);
        }
    }
}

impl Render for WifiMenu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();
        let enabled = self.state.radio_enabled;
        let active_net = if enabled {
            self.state
                .networks
                .iter()
                .find(|net| net.connected)
                .cloned()
        } else {
            None
        };
        let available_nets: Vec<WifiNetwork> = if enabled {
            self.state
                .networks
                .iter()
                .filter(|net| !net.connected)
                .take(if self.prompt_ssid.is_some() { 4 } else { 6 })
                .cloned()
                .collect()
        } else {
            Vec::new()
        };

        let status_banner = self
            .error_message
            .as_ref()
            .map(|msg| (palette.urgent, msg.clone()))
            .or_else(|| {
                self.busy_message
                    .as_ref()
                    .map(|msg| (palette.accent, msg.clone()))
            });

        let mut target_h = 42. + 24.; // header + vertical padding (12 top/bottom)
        if status_banner.is_some() {
            target_h += 24.;
        }
        if self.prompt_ssid.is_some() {
            target_h += 120.;
        }
        if !enabled || self.state.networks.is_empty() {
            target_h += 76.;
        } else {
            if active_net.is_some() {
                target_h += 50.;
                if !available_nets.is_empty() {
                    target_h += 17.; // divider + gaps
                }
            }
            if !available_nets.is_empty() {
                let n = available_nets.len() as f32;
                target_h += n * 38. + (n - 1.).max(0.) * 2.;
            }
        }
        let target_h = target_h.clamp(142., 420.);
        if (target_h - self.last_height).abs() > 0.5 {
            self.last_height = target_h;
            window.resize(size(px(WIDTH), px(target_h)));
        }

        let count_hint = (enabled && !self.state.networks.is_empty())
            .then(|| format!("{}", self.state.networks.len()));

        let header = div()
            .h(px(42.))
            .px(px(14.))
            .flex()
            .items_center()
            .justify_between()
            .border_b_1()
            .border_color(rgb(palette.border))
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(8.))
                    .child(
                        div()
                            .font_family("Material Symbols Rounded")
                            .text_size(px(18.))
                            .line_height(px(18.))
                            .text_color(rgb(if enabled {
                                palette.accent
                            } else {
                                palette.muted
                            }))
                            .child(if enabled { "\u{e63e}" } else { "\u{e648}" }),
                    )
                    .child(
                        div()
                            .text_color(rgb(palette.fg))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child("Wi-Fi"),
                    )
                    .when_some(count_hint, |el, count| {
                        el.child(
                            div()
                                .px(px(6.))
                                .py(px(1.))
                                .bg(rgb(palette.border))
                                .text_size(px(11.))
                                .text_color(rgb(palette.muted))
                                .child(count),
                        )
                    }),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .when(enabled, |el| {
                        el.child(
                            div()
                                .id("wifi-rescan")
                                .size(px(24.))
                                .flex()
                                .items_center()
                                .justify_center()
                                .cursor_pointer()
                                .font_family("Material Symbols Rounded")
                                .text_size(px(16.))
                                .text_color(rgb(palette.muted))
                                .when(pointer_in, |el| {
                                    el.hover(|s| {
                                        s.bg(rgb(palette.border)).text_color(rgb(palette.fg))
                                    })
                                })
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| view.refresh(true, cx)),
                                )
                                .child("\u{e5d5}"),
                        )
                    })
                    .child(
                        div()
                            .id("wifi-radio-toggle")
                            .h(px(24.))
                            .px(px(10.))
                            .flex()
                            .items_center()
                            .border_1()
                            .border_color(rgb(if enabled {
                                palette.accent
                            } else {
                                palette.border
                            }))
                            .bg(rgb(if enabled { palette.accent } else { palette.bg }))
                            .text_color(rgb(if enabled { palette.ink } else { palette.muted }))
                            .text_size(px(11.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .cursor_pointer()
                            .when(pointer_in && !enabled, |el| {
                                el.hover(|s| s.bg(rgb(palette.border)).text_color(rgb(palette.fg)))
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(|view, _, _, cx| view.toggle_radio(cx)),
                            )
                            .child(if enabled { "On" } else { "Off" }),
                    )
                    .child(
                        div()
                            .id("wifi-close")
                            .size(px(24.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .cursor_pointer()
                            .font_family("Material Symbols Rounded")
                            .text_size(px(16.))
                            .text_color(rgb(palette.muted))
                            .when(pointer_in, |el| {
                                el.hover(|s| s.bg(rgb(palette.border)).text_color(rgb(palette.fg)))
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(|view, _, window, cx| view.close(window, cx)),
                            )
                            .child("\u{e5cd}"),
                    ),
            );

        let prompt = self.prompt_ssid.as_ref().map(|ssid| {
            let shown = if self.show_password {
                self.password.clone()
            } else {
                "\u{2022}".repeat(self.password.chars().count())
            };
            let is_empty = self.password.is_empty();
            div()
                .w_full()
                .p(px(10.))
                .flex()
                .flex_col()
                .gap(px(8.))
                .border_1()
                .border_color(rgb(palette.accent))
                .bg(rgb(palette.bg))
                .child(
                    div()
                        .text_size(px(12.))
                        .font_weight(FontWeight::MEDIUM)
                        .truncate()
                        .child(format!("Password for {ssid}")),
                )
                .child(
                    div()
                        .h(px(30.))
                        .px(px(8.))
                        .flex()
                        .items_center()
                        .justify_between()
                        .border_1()
                        .border_color(rgb(palette.border))
                        .child(
                            div()
                                .flex_1()
                                .min_w_0()
                                .truncate()
                                .text_size(px(12.))
                                .text_color(rgb(if is_empty { palette.muted } else { palette.fg }))
                                .child(if is_empty {
                                    "Type or Ctrl+V password…".to_owned()
                                } else {
                                    shown
                                }),
                        )
                        .child(
                            div()
                                .id("wifi-pw-eye")
                                .size(px(22.))
                                .flex()
                                .items_center()
                                .justify_center()
                                .cursor_pointer()
                                .font_family("Material Symbols Rounded")
                                .text_size(px(16.))
                                .text_color(rgb(palette.muted))
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| {
                                        view.show_password = !view.show_password;
                                        cx.notify();
                                    }),
                                )
                                .child(if self.show_password {
                                    "\u{e8f5}"
                                } else {
                                    "\u{e8f4}"
                                }),
                        ),
                )
                .child(
                    div()
                        .flex()
                        .gap(px(8.))
                        .child(
                            div()
                                .id("wifi-pw-cancel")
                                .flex_1()
                                .h(px(28.))
                                .flex()
                                .items_center()
                                .justify_center()
                                .border_1()
                                .border_color(rgb(palette.border))
                                .text_size(px(12.))
                                .text_color(rgb(palette.muted))
                                .cursor_pointer()
                                .when(pointer_in, |el| el.hover(|s| s.bg(rgb(palette.border))))
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| {
                                        view.prompt_ssid = None;
                                        view.password.clear();
                                        view.error_message = None;
                                        cx.notify();
                                    }),
                                )
                                .child("Cancel"),
                        )
                        .child(
                            div()
                                .id("wifi-pw-connect")
                                .flex_1()
                                .h(px(28.))
                                .flex()
                                .items_center()
                                .justify_center()
                                .bg(rgb(palette.accent))
                                .text_color(rgb(palette.ink))
                                .text_size(px(12.))
                                .font_weight(FontWeight::SEMIBOLD)
                                .cursor_pointer()
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| view.submit_password(cx)),
                                )
                                .child("Connect"),
                        ),
                )
        });

        let body = if !enabled {
            div()
                .flex_1()
                .flex()
                .items_center()
                .justify_center()
                .gap(px(8.))
                .text_color(rgb(palette.muted))
                .child(
                    div()
                        .font_family("Material Symbols Rounded")
                        .text_size(px(18.))
                        .child("\u{e648}"),
                )
                .child("Wi-Fi is turned off")
        } else if self.loading && self.state.networks.is_empty() {
            div()
                .flex_1()
                .flex()
                .items_center()
                .justify_center()
                .text_color(rgb(palette.muted))
                .child("Scanning nearby networks…")
        } else if self.state.networks.is_empty() {
            div()
                .flex_1()
                .flex()
                .items_center()
                .justify_center()
                .text_color(rgb(palette.muted))
                .child("No Wi-Fi networks found")
        } else {
            let active_card = active_net.as_ref().map(|net| {
                let icon = signal_icon(net.signal);
                div()
                    .id("wifi-active-row")
                    .w_full()
                    .h(px(50.))
                    .flex()
                    .items_center()
                    .border_1()
                    .border_color(rgb(palette.accent))
                    .bg(rgb(palette.border))
                    .child(div().w(px(3.)).h_full().bg(rgb(palette.accent)))
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .px(px(10.))
                            .flex()
                            .items_center()
                            .justify_between()
                            .gap(px(8.))
                            .child(
                                div()
                                    .flex_1()
                                    .min_w_0()
                                    .flex()
                                    .items_center()
                                    .gap(px(10.))
                                    .child(
                                        div()
                                            .font_family("Material Symbols Rounded")
                                            .text_size(px(20.))
                                            .line_height(px(20.))
                                            .text_color(rgb(palette.accent))
                                            .child(icon),
                                    )
                                    .child(
                                        div()
                                            .flex_1()
                                            .min_w_0()
                                            .flex()
                                            .flex_col()
                                            .child(
                                                div()
                                                    .text_size(px(13.))
                                                    .font_weight(FontWeight::SEMIBOLD)
                                                    .text_color(rgb(palette.fg))
                                                    .truncate()
                                                    .child(net.ssid.clone()),
                                            )
                                            .child(
                                                div()
                                                    .text_size(px(11.))
                                                    .text_color(rgb(palette.accent))
                                                    .child(format!("Connected · {}%", net.signal)),
                                            ),
                                    ),
                            )
                            .child(
                                div()
                                    .id("wifi-disconnect-btn")
                                    .h(px(24.))
                                    .px(px(9.))
                                    .flex()
                                    .items_center()
                                    .justify_center()
                                    .border_1()
                                    .border_color(rgb(palette.accent))
                                    .bg(rgb(palette.bg))
                                    .text_size(px(11.))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(rgb(palette.fg))
                                    .cursor_pointer()
                                    .when(pointer_in, |el| {
                                        el.hover(|s| {
                                            s.bg(rgb(palette.accent)).text_color(rgb(palette.ink))
                                        })
                                    })
                                    .on_mouse_down(
                                        MouseButton::Left,
                                        cx.listener(|view, _, _, cx| view.disconnect_active(cx)),
                                    )
                                    .child("Disconnect"),
                            ),
                    )
            });

            let has_both = active_net.is_some() && !available_nets.is_empty();
            div()
                .flex_1()
                .flex()
                .flex_col()
                .gap(px(2.))
                .when_some(active_card, |el, card| el.child(card))
                .when(has_both, |el| {
                    el.child(div().w_full().h(px(1.)).my(px(6.)).bg(rgb(palette.border)))
                })
                .children(available_nets.into_iter().enumerate().map(|(idx, net)| {
                    let saved = net.saved;
                    let secured = net.secured;
                    let net_clone = net.clone();
                    let forget_ssid = net.ssid.clone();
                    let icon = signal_icon(net.signal);

                    div()
                        .id(("wifi-row", idx))
                        .w_full()
                        .h(px(38.))
                        .px(px(10.))
                        .flex()
                        .items_center()
                        .justify_between()
                        .gap(px(8.))
                        .cursor_pointer()
                        .when(pointer_in, |el| el.hover(|s| s.bg(rgb(palette.border))))
                        .on_mouse_down(
                            MouseButton::Left,
                            cx.listener(move |view, _, _, cx| {
                                if net_clone.saved || !net_clone.secured {
                                    view.connect_saved_or_open(&net_clone, cx);
                                } else {
                                    view.prompt_ssid = Some(net_clone.ssid.clone());
                                    view.password.clear();
                                    view.error_message = None;
                                    cx.notify();
                                }
                            }),
                        )
                        .child(
                            div()
                                .flex_1()
                                .min_w_0()
                                .flex()
                                .items_center()
                                .gap(px(10.))
                                .child(
                                    div()
                                        .font_family("Material Symbols Rounded")
                                        .text_size(px(18.))
                                        .line_height(px(18.))
                                        .text_color(rgb(if net.signal >= 50 {
                                            palette.fg
                                        } else {
                                            palette.muted
                                        }))
                                        .child(icon),
                                )
                                .child(
                                    div()
                                        .flex_1()
                                        .min_w_0()
                                        .truncate()
                                        .text_size(px(13.))
                                        .font_weight(if saved {
                                            FontWeight::MEDIUM
                                        } else {
                                            FontWeight::NORMAL
                                        })
                                        .text_color(rgb(palette.fg))
                                        .child(net.ssid.clone()),
                                ),
                        )
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(6.))
                                .flex_shrink_0()
                                .when(saved, |el| {
                                    el.child(
                                        div()
                                            .id(("wifi-forget", idx))
                                            .size(px(22.))
                                            .flex()
                                            .items_center()
                                            .justify_center()
                                            .font_family("Material Symbols Rounded")
                                            .text_size(px(15.))
                                            .text_color(rgb(palette.muted))
                                            .when(pointer_in, |el| {
                                                el.hover(|s| s.text_color(rgb(palette.urgent)))
                                            })
                                            .on_mouse_down(
                                                MouseButton::Left,
                                                cx.listener(move |view, _, _, cx| {
                                                    cx.stop_propagation();
                                                    view.forget_network(forget_ssid.clone(), cx);
                                                }),
                                            )
                                            .child("\u{e872}"),
                                    )
                                })
                                .when(secured, |el| {
                                    el.child(
                                        div()
                                            .font_family("Material Symbols Rounded")
                                            .text_size(px(13.))
                                            .text_color(rgb(palette.muted))
                                            .child("\u{e897}"),
                                    )
                                })
                                .child(
                                    div()
                                        .w(px(30.))
                                        .flex()
                                        .justify_end()
                                        .text_size(px(11.))
                                        .text_color(rgb(palette.muted))
                                        .child(format!("{}%", net.signal)),
                                ),
                        )
                }))
        };

        div()
            .size_full()
            .flex()
            .flex_col()
            .bg(rgb(palette.bg))
            .border_1()
            .border_color(rgb(palette.border))
            .font_family("Readex Pro")
            .text_size(px(13.))
            .text_color(rgb(palette.fg))
            .track_focus(&self.focus)
            .on_key_down(cx.listener(Self::on_key))
            .child(header)
            .child(
                div()
                    .flex_1()
                    .p(px(12.))
                    .flex()
                    .flex_col()
                    .gap(px(8.))
                    .when_some(status_banner, |el, (color, text)| {
                        el.child(
                            div()
                                .text_size(px(12.))
                                .text_color(rgb(color))
                                .truncate()
                                .child(text),
                        )
                    })
                    .when_some(prompt, |el, box_el| el.child(box_el))
                    .child(body),
            )
    }
}

fn signal_icon(signal: u8) -> &'static str {
    match signal {
        0..=25 => "\u{ebe4}",  // network_wifi_1_bar
        26..=50 => "\u{ebd6}", // network_wifi_2_bar
        51..=75 => "\u{ebe1}", // network_wifi_3_bar
        _ => "\u{e63e}",       // wifi
    }
}

fn run_nmcli(args: &[&str]) -> Result<(), String> {
    let output = Command::new("nmcli")
        .args(args)
        .output()
        .map_err(|e| format!("Failed to run nmcli: {e}"))?;
    if output.status.success() {
        Ok(())
    } else {
        let stderr = String::from_utf8_lossy(&output.stderr).trim().to_owned();
        let stdout = String::from_utf8_lossy(&output.stdout).trim().to_owned();
        Err(if !stderr.is_empty() {
            stderr
        } else if !stdout.is_empty() {
            stdout
        } else {
            "Wi-Fi action failed".into()
        })
    }
}

fn nmcli_output(args: &[&str]) -> Option<String> {
    let output = Command::new("nmcli").args(args).output().ok()?;
    output
        .status
        .success()
        .then(|| String::from_utf8_lossy(&output.stdout).into_owned())
}

fn split_nmcli_terse(line: &str) -> Vec<String> {
    let mut parts = Vec::new();
    let mut current = String::new();
    let mut chars = line.chars();
    while let Some(ch) = chars.next() {
        match ch {
            '\\' => {
                if let Some(next) = chars.next() {
                    current.push(next);
                }
            }
            ':' => {
                parts.push(std::mem::take(&mut current));
            }
            _ => current.push(ch),
        }
    }
    parts.push(current);
    parts
}

fn query_wifi(rescan: bool) -> WifiState {
    let radio_enabled = nmcli_output(&["radio", "wifi"])
        .is_some_and(|out| out.trim().eq_ignore_ascii_case("enabled"));
    let device = nmcli_output(&["-t", "-f", "DEVICE,TYPE", "dev", "status"]).and_then(|out| {
        out.lines().find_map(|line| {
            let cols = split_nmcli_terse(line);
            (cols.get(1).map(String::as_str) == Some("wifi"))
                .then(|| cols.first().cloned())
                .flatten()
        })
    });
    if !radio_enabled {
        return WifiState {
            radio_enabled,
            device,
            networks: Vec::new(),
        };
    }

    let mut saved_ssids = HashSet::new();
    if let Some(cons) = nmcli_output(&["-t", "-f", "NAME,TYPE", "connection", "show"]) {
        for line in cons.lines() {
            let cols = split_nmcli_terse(line);
            if cols.get(1).map(String::as_str) == Some("802-11-wireless")
                && let Some(name) = cols.first()
                && !name.is_empty()
            {
                saved_ssids.insert(name.clone());
            }
        }
    }

    let args = if rescan {
        [
            "-t",
            "-f",
            "IN-USE,SSID,SECURITY,SIGNAL",
            "dev",
            "wifi",
            "list",
            "--rescan",
            "yes",
        ]
    } else {
        [
            "-t",
            "-f",
            "IN-USE,SSID,SECURITY,SIGNAL",
            "dev",
            "wifi",
            "list",
            "--rescan",
            "no",
        ]
    };
    let raw = nmcli_output(&args).unwrap_or_default();
    let mut by_ssid: HashMap<String, WifiNetwork> = HashMap::new();
    for line in raw.lines() {
        let cols = split_nmcli_terse(line);
        if cols.len() < 4 {
            continue;
        }
        let connected = cols[0].trim() == "*";
        let ssid = cols[1].trim().to_owned();
        if ssid.is_empty() {
            continue;
        }
        let sec = cols[2].trim();
        let secured = !sec.is_empty() && sec != "--";
        let signal = cols[3].trim().parse::<u8>().unwrap_or(0).min(100);
        let saved = saved_ssids.contains(&ssid);

        by_ssid
            .entry(ssid.clone())
            .and_modify(|existing| {
                if connected {
                    existing.connected = true;
                }
                if signal > existing.signal {
                    existing.signal = signal;
                }
                existing.secured |= secured;
                existing.saved |= saved;
            })
            .or_insert(WifiNetwork {
                ssid,
                signal,
                secured,
                connected,
                saved,
            });
    }

    let mut networks: Vec<WifiNetwork> = by_ssid.into_values().collect();
    networks.sort_by(|a, b| {
        b.connected
            .cmp(&a.connected)
            .then_with(|| b.saved.cmp(&a.saved))
            .then_with(|| b.signal.cmp(&a.signal))
            .then_with(|| a.ssid.cmp(&b.ssid))
    });
    WifiState {
        radio_enabled,
        device,
        networks,
    }
}
