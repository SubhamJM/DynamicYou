use std::{cell::RefCell, path::PathBuf, rc::Rc, thread};

use gpui::{
    App, Bounds, Context, DisplayId, FocusHandle, FontWeight, KeyDownEvent, MouseButton, Pixels,
    ScrollEvent, Window, WindowBounds, WindowKind, WindowOptions, canvas, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, relative, rgb, size,
};

use crate::{
    Palette, command_output,
    status::{Profile, Status, Tone},
    sway,
};

pub const WIDTH: f32 = 340.;
pub const HEIGHT: f32 = 424.;

pub struct ControlCenter {
    pub directory: PathBuf,
    pub palette: Palette,
    pub status: Option<Status>,
    focus: FocusHandle,
    volume_bounds: Rc<RefCell<Option<Bounds<Pixels>>>>,
    brightness_bounds: Rc<RefCell<Option<Bounds<Pixels>>>>,
    on_open_wifi: Rc<dyn Fn(&mut App)>,
    on_open_bluetooth: Rc<dyn Fn(&mut App)>,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl ControlCenter {
    #[allow(clippy::too_many_arguments)]
    pub fn new(
        directory: PathBuf,
        palette: Palette,
        status: Option<Status>,
        on_open_wifi: Rc<dyn Fn(&mut App)>,
        on_open_bluetooth: Rc<dyn Fn(&mut App)>,
        on_close: Rc<dyn Fn(&mut Window, &mut App)>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> Self {
        let focus = cx.focus_handle();
        focus.focus(window, cx);
        Self {
            directory,
            palette,
            status,
            focus,
            volume_bounds: Rc::new(RefCell::new(None)),
            brightness_bounds: Rc::new(RefCell::new(None)),
            on_open_wifi,
            on_open_bluetooth,
            on_close,
        }
    }

    pub fn window_options(display_id: DisplayId) -> WindowOptions {
        WindowOptions {
            app_id: Some("zenith-control-center".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-control-center".into(),
                anchor: Anchor::TOP | Anchor::RIGHT,
                layer: Layer::Overlay,
                exclusive_zone: None,
                exclusive_edge: None,
                margin: Some((px(6.), px(8.), px(0.), px(0.))),
                keyboard_interactivity: KeyboardInteractivity::OnDemand,
            }),
            ..Default::default()
        }
    }

    fn close(&self, window: &mut Window, cx: &mut App) {
        (self.on_close)(window, cx);
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        if event.keystroke.key == "escape" {
            self.close(window, cx);
        }
    }

    fn run_and_refresh(&self, program: impl Into<PathBuf>, args: Vec<String>) {
        let program = program.into();
        thread::spawn(move || {
            let arg_refs: Vec<&str> = args.iter().map(String::as_str).collect();
            let _ = command_output(&program.to_string_lossy(), &arg_refs);
            sway::refresh_status();
        });
    }

    fn toggle_bluetooth(&self) {
        let on = self
            .status
            .as_ref()
            .is_some_and(|s| s.bluetooth.tone != Tone::Muted);
        self.run_and_refresh(
            "bluetoothctl",
            vec!["power".into(), if on { "off" } else { "on" }.into()],
        );
    }

    fn tile(
        &self,
        id: &'static str,
        icon: &'static str,
        title: &'static str,
        subtitle: String,
        active: bool,
        pointer_in: bool,
    ) -> gpui::Stateful<gpui::Div> {
        let palette = self.palette;
        let bg = if active { palette.accent } else { palette.bg };
        let fg = if active { palette.ink } else { palette.fg };
        let sub = if active { palette.ink } else { palette.muted };
        div()
            .id(id)
            .flex_1()
            .h(px(48.))
            .px(px(10.))
            .flex()
            .items_center()
            .gap(px(9.))
            .bg(rgb(bg))
            .border_1()
            .border_color(rgb(if active {
                palette.accent
            } else {
                palette.border
            }))
            .cursor_pointer()
            .when(pointer_in && !active, |el| {
                el.hover(|style| style.bg(rgb(palette.border)))
            })
            .child(
                div()
                    .font_family("Material Symbols Rounded")
                    .text_size(px(20.))
                    .line_height(px(20.))
                    .text_color(rgb(fg))
                    .child(icon),
            )
            .child(
                div()
                    .min_w_0()
                    .flex()
                    .flex_col()
                    .child(
                        div()
                            .text_size(px(13.))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(rgb(fg))
                            .truncate()
                            .child(title),
                    )
                    .child(
                        div()
                            .text_size(px(11.))
                            .text_color(rgb(sub))
                            .truncate()
                            .child(subtitle),
                    ),
            )
    }

    fn slider_card(
        &self,
        id: &'static str,
        icon: &'static str,
        label: &'static str,
        pct: Option<u8>,
        readout: String,
        bounds_slot: Rc<RefCell<Option<Bounds<Pixels>>>>,
        on_step: impl Fn(i8) + Clone + 'static,
        on_set: impl Fn(u8) + Clone + 'static,
        pointer_in: bool,
    ) -> impl IntoElement {
        let palette = self.palette;
        let fill_ratio = pct.unwrap_or(0).min(100) as f32 / 100.;
        let dec = on_step.clone();
        let inc = on_step.clone();
        let wheel_cb = on_step;
        let click_bounds = bounds_slot.clone();
        let track_bounds = bounds_slot;

        div()
            .id(id)
            .w_full()
            .px(px(12.))
            .py(px(9.))
            .flex()
            .flex_col()
            .gap(px(7.))
            .border_1()
            .border_color(rgb(palette.border))
            .on_scroll(move |event: &ScrollEvent, _, _| {
                let y = event.delta.pixel_delta(px(30.)).y;
                if y > px(0.) {
                    wheel_cb(5);
                } else if y < px(0.) {
                    wheel_cb(-5);
                }
            })
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(7.))
                            .child(
                                div()
                                    .font_family("Material Symbols Rounded")
                                    .text_size(px(18.))
                                    .line_height(px(18.))
                                    .text_color(rgb(palette.accent))
                                    .child(icon),
                            )
                            .child(
                                div()
                                    .text_size(px(13.))
                                    .font_weight(FontWeight::MEDIUM)
                                    .child(label),
                            ),
                    )
                    .child(
                        div()
                            .text_size(px(12.))
                            .text_color(rgb(palette.muted))
                            .child(readout),
                    ),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(8.))
                    .child(
                        div()
                            .id((id, 1_u32))
                            .size(px(22.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .border_1()
                            .border_color(rgb(palette.border))
                            .cursor_pointer()
                            .font_family("Material Symbols Rounded")
                            .text_size(px(15.))
                            .when(pointer_in, |el| {
                                el.hover(|style| style.bg(rgb(palette.border)))
                            })
                            .on_mouse_down(MouseButton::Left, move |_, _, _| dec(-5))
                            .child("\u{e15b}"),
                    )
                    .child(
                        div()
                            .id((id, 2_u32))
                            .relative()
                            .flex_1()
                            .h(px(12.))
                            .bg(rgb(palette.border))
                            .cursor_pointer()
                            .on_mouse_down(MouseButton::Left, move |event, _, _| {
                                if let Some(bounds) = *click_bounds.borrow() {
                                    let width = f32::from(bounds.size.width).max(1.);
                                    let rel = (f32::from(event.position.x - bounds.left()) / width)
                                        .clamp(0., 1.);
                                    on_set((rel * 100.).round() as u8);
                                }
                            })
                            .child(
                                div()
                                    .h_full()
                                    .w(relative(fill_ratio))
                                    .bg(rgb(palette.accent)),
                            )
                            .child(
                                canvas(
                                    move |bounds, _, _| {
                                        track_bounds.replace(Some(bounds));
                                    },
                                    |_, _, _, _| {},
                                )
                                .absolute()
                                .inset_0(),
                            ),
                    )
                    .child(
                        div()
                            .id((id, 3_u32))
                            .size(px(22.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .border_1()
                            .border_color(rgb(palette.border))
                            .cursor_pointer()
                            .font_family("Material Symbols Rounded")
                            .text_size(px(15.))
                            .when(pointer_in, |el| {
                                el.hover(|style| style.bg(rgb(palette.border)))
                            })
                            .on_mouse_down(MouseButton::Left, move |_, _, _| inc(5))
                            .child("\u{e145}"),
                    ),
            )
    }
}

impl Render for ControlCenter {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();
        let status = self.status.clone();

        let night_on = status.as_ref().is_some_and(|s| s.night.tone != Tone::Muted);
        let wifi_on = status.as_ref().is_some_and(|s| s.wifi.tone != Tone::Muted);
        let bt_on = status
            .as_ref()
            .is_some_and(|s| s.bluetooth.tone != Tone::Muted);
        let muted = status.as_ref().is_some_and(|s| s.muted);
        let dnd_on = status.as_ref().is_some_and(|s| s.dnd);
        let awake_on = status.as_ref().is_some_and(|s| s.keep_awake);
        let profile = status.as_ref().map_or(Profile::Balanced, |s| s.profile);

        let night_icon = status.as_ref().map_or("\u{eb76}", |s| s.night.icon);
        let wifi_icon = status.as_ref().map_or("\u{e63e}", |s| s.wifi.icon);
        let wifi_sub = status.as_ref().map_or("Wi-Fi".to_owned(), |s| {
            s.wifi.value.clone().unwrap_or_else(|| s.wifi.label.clone())
        });
        let bt_icon = status.as_ref().map_or("\u{e1a9}", |s| s.bluetooth.icon);
        let bt_sub = status.as_ref().map_or("Off".to_owned(), |s| {
            s.bluetooth
                .label
                .strip_prefix("Bluetooth connected to ")
                .map(str::to_owned)
                .unwrap_or_else(|| if bt_on { "On".into() } else { "Off".into() })
        });
        let sound_icon = status.as_ref().map_or("\u{e050}", |s| s.sound.icon);
        let sound_pct = status.as_ref().and_then(|s| s.volume_pct);
        let sound_readout = if muted {
            "Muted".to_owned()
        } else {
            sound_pct.map_or_else(|| "--".to_owned(), |p| format!("{p}%"))
        };
        let bright_icon = status.as_ref().map_or("\u{e1ac}", |s| s.brightness.icon);
        let bright_pct = status.as_ref().and_then(|s| s.brightness_pct);
        let bright_readout = bright_pct.map_or_else(|| "--".to_owned(), |p| format!("{p}%"));

        let night_tile = self
            .tile(
                "cc-night",
                night_icon,
                "Night Light",
                if night_on { "On".into() } else { "Off".into() },
                night_on,
                pointer_in,
            )
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(|view, _, _, _| {
                    let action = view.directory.join("action");
                    view.run_and_refresh(action, vec!["night-light".into(), "toggle".into()]);
                }),
            );

        let bt_tile = self
            .tile("cc-bt", bt_icon, "Bluetooth", bt_sub, bt_on, pointer_in)
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(|view, _, _, _| view.toggle_bluetooth()),
            )
            .on_mouse_down(
                MouseButton::Right,
                cx.listener(|view, _, _, cx| (view.on_open_bluetooth)(cx)),
            );

        let wifi_tile = self
            .tile(
                "cc-wifi", wifi_icon, "Network", wifi_sub, wifi_on, pointer_in,
            )
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(|view, _, _, cx| (view.on_open_wifi)(cx)),
            );

        let audio_sub = if muted {
            "Muted".into()
        } else if let Some(pct) = sound_pct {
            format!("{pct}%")
        } else {
            "Unavailable".into()
        };
        let mute_tile = self
            .tile(
                "cc-mute",
                sound_icon,
                "Audio",
                audio_sub,
                !muted && sound_pct.is_some(),
                pointer_in,
            )
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(|view, _, _, _| {
                    view.run_and_refresh(
                        "wpctl",
                        vec![
                            "set-mute".into(),
                            "@DEFAULT_AUDIO_SINK@".into(),
                            "toggle".into(),
                        ],
                    );
                }),
            );

        let dnd_tile = self
            .tile(
                "cc-dnd",
                if dnd_on { "\u{e7f6}" } else { "\u{e7f4}" },
                "Do Not Disturb",
                if dnd_on { "On".into() } else { "Off".into() },
                dnd_on,
                pointer_in,
            )
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(|view, _, _, _| {
                    view.run_and_refresh(
                        "makoctl",
                        vec!["mode".into(), "-t".into(), "do-not-disturb".into()],
                    );
                }),
            );

        let awake_tile = self
            .tile(
                "cc-awake",
                "\u{efef}",
                "Keep Awake",
                if awake_on { "On".into() } else { "Off".into() },
                awake_on,
                pointer_in,
            )
            .on_mouse_down(
                MouseButton::Left,
                cx.listener(|view, _, _, _| {
                    let action = view.directory.join("action");
                    view.run_and_refresh(action, vec!["keep-awake".into(), "toggle".into()]);
                }),
            );

        let profile_row = div()
            .w_full()
            .h(px(34.))
            .flex()
            .border_1()
            .border_color(rgb(palette.border))
            .children(
                [
                    ("cc-prof-saver", Profile::Saver, "power-saver", "Saver"),
                    (
                        "cc-prof-balanced",
                        Profile::Balanced,
                        "balanced",
                        "Balanced",
                    ),
                    ("cc-prof-perf", Profile::Performance, "performance", "Perf"),
                ]
                .into_iter()
                .enumerate()
                .map(|(idx, (id, kind, cli_arg, label))| {
                    let active = profile == kind;
                    div()
                        .id(id)
                        .flex_1()
                        .h_full()
                        .flex()
                        .items_center()
                        .justify_center()
                        .when(idx > 0, |el| {
                            el.border_l_1().border_color(rgb(palette.border))
                        })
                        .bg(rgb(if active { palette.accent } else { palette.bg }))
                        .text_color(rgb(if active { palette.ink } else { palette.muted }))
                        .text_size(px(12.))
                        .when(active, |el| el.font_weight(FontWeight::SEMIBOLD))
                        .cursor_pointer()
                        .when(pointer_in && !active, |el| {
                            el.hover(|style| style.bg(rgb(palette.border)))
                        })
                        .on_mouse_down(
                            MouseButton::Left,
                            cx.listener(move |view, _, _, _| {
                                view.run_and_refresh(
                                    "powerprofilesctl",
                                    vec!["set".into(), cli_arg.into()],
                                );
                            }),
                        )
                        .child(label)
                }),
            );

        let run_wpctl_delta = move |delta: i8| {
            let arg = if delta > 0 {
                format!("{delta}%+")
            } else {
                format!("{}%-", delta.unsigned_abs())
            };
            thread::spawn(move || {
                if delta > 0 {
                    let _ = command_output(
                        "wpctl",
                        &["set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", &arg],
                    );
                } else {
                    let _ = command_output("wpctl", &["set-volume", "@DEFAULT_AUDIO_SINK@", &arg]);
                }
                sway::refresh_status();
            });
        };
        let run_wpctl_set = move |pct: u8| {
            let arg = format!("{}%", pct.min(100));
            thread::spawn(move || {
                let _ = command_output(
                    "wpctl",
                    &["set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", &arg],
                );
                sway::refresh_status();
            });
        };
        let run_bright_delta = move |delta: i8| {
            thread::spawn(move || {
                if delta > 0 {
                    let arg = format!("+{delta}%");
                    let _ =
                        command_output("brightnessctl", &["--class=backlight", "-q", "set", &arg]);
                } else {
                    let arg = format!("{}%-", delta.unsigned_abs());
                    let _ = command_output(
                        "brightnessctl",
                        &["--class=backlight", "-q", "--min-value=4", "set", &arg],
                    );
                }
                sway::refresh_status();
            });
        };
        let run_bright_set = move |pct: u8| {
            let arg = format!("{}%", pct.clamp(2, 100));
            thread::spawn(move || {
                let _ = command_output("brightnessctl", &["--class=backlight", "-q", "set", &arg]);
                sway::refresh_status();
            });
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
            .child(
                div()
                    .h(px(38.))
                    .px(px(14.))
                    .flex()
                    .items_center()
                    .justify_between()
                    .border_b_1()
                    .border_color(rgb(palette.border))
                    .child(
                        div()
                            .text_color(rgb(palette.accent))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child("Control Center"),
                    )
                    .child(
                        div()
                            .id("cc-close")
                            .size(px(24.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .cursor_pointer()
                            .font_family("Material Symbols Rounded")
                            .text_size(px(17.))
                            .text_color(rgb(palette.muted))
                            .when(pointer_in, |el| {
                                el.hover(|style| {
                                    style.bg(rgb(palette.border)).text_color(rgb(palette.fg))
                                })
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(|view, _, window, cx| view.close(window, cx)),
                            )
                            .child("\u{e5cd}"),
                    ),
            )
            .child(
                div()
                    .flex_1()
                    .p(px(14.))
                    .flex()
                    .flex_col()
                    .gap(px(10.))
                    .child(div().flex().gap(px(8.)).child(night_tile).child(bt_tile))
                    .child(div().flex().gap(px(8.)).child(wifi_tile).child(mute_tile))
                    .child(div().flex().gap(px(8.)).child(dnd_tile).child(awake_tile))
                    .child(profile_row)
                    .child(self.slider_card(
                        "cc-volume",
                        sound_icon,
                        "Volume",
                        sound_pct,
                        sound_readout,
                        self.volume_bounds.clone(),
                        run_wpctl_delta,
                        run_wpctl_set,
                        pointer_in,
                    ))
                    .child(self.slider_card(
                        "cc-brightness",
                        bright_icon,
                        "Brightness",
                        bright_pct,
                        bright_readout,
                        self.brightness_bounds.clone(),
                        run_bright_delta,
                        run_bright_set,
                        pointer_in,
                    )),
            )
    }
}
