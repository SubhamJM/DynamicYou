use std::{path::PathBuf, rc::Rc};

use gpui::{
    App, Bounds, Context, DisplayId, FocusHandle, FontWeight, KeyDownEvent, MouseButton, Window,
    WindowBounds, WindowKind, WindowOptions, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, rgb, size,
};

use crate::{Palette, launch, sway};

pub const WIDTH: f32 = 268.;
pub const HEIGHT: f32 = 262.;

#[derive(Clone, Copy, PartialEq, Eq)]
enum PowerAction {
    Lock,
    Suspend,
    Logout,
    Reboot,
    Shutdown,
}

impl PowerAction {
    const ALL: [Self; 5] = [
        Self::Lock,
        Self::Suspend,
        Self::Logout,
        Self::Reboot,
        Self::Shutdown,
    ];

    fn icon(self) -> &'static str {
        match self {
            Self::Lock => "\u{e897}",
            Self::Suspend => "\u{ef44}",
            Self::Logout => "\u{e9ba}",
            Self::Reboot => "\u{f053}",
            Self::Shutdown => "\u{e8ac}",
        }
    }

    fn label(self) -> &'static str {
        match self {
            Self::Lock => "Lock",
            Self::Suspend => "Suspend",
            Self::Logout => "Log out",
            Self::Reboot => "Restart",
            Self::Shutdown => "Power off",
        }
    }

    fn subtitle(self) -> &'static str {
        match self {
            Self::Lock => "Lock screen",
            Self::Suspend => "Lock and sleep",
            Self::Logout => "End Sway session",
            Self::Reboot => "Reboot computer",
            Self::Shutdown => "Shut down computer",
        }
    }

    fn needs_confirm(self) -> bool {
        matches!(self, Self::Logout | Self::Reboot | Self::Shutdown)
    }

    fn is_destructive(self) -> bool {
        matches!(self, Self::Reboot | Self::Shutdown)
    }

    fn execute(self, directory: &std::path::Path) {
        let lock_conf = directory.join("lock.conf");
        let lock_arg = lock_conf.to_string_lossy().into_owned();
        match self {
            Self::Lock => launch("swaylock", &["-f", "-C", &lock_arg]),
            Self::Suspend => launch(
                "sh",
                &[
                    "-c",
                    "swaylock -f -C \"$1\" && systemctl suspend",
                    "sh",
                    &lock_arg,
                ],
            ),
            Self::Logout => {
                let _ = sway::command("exit");
            }
            Self::Reboot => launch("systemctl", &["reboot"]),
            Self::Shutdown => launch("systemctl", &["poweroff"]),
        }
    }
}

pub struct PowerMenu {
    pub directory: PathBuf,
    pub palette: Palette,
    focus: FocusHandle,
    selected: usize,
    pending_confirm: Option<PowerAction>,
    last_height: f32,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl PowerMenu {
    pub fn new(
        directory: PathBuf,
        palette: Palette,
        on_close: Rc<dyn Fn(&mut Window, &mut App)>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> Self {
        let focus = cx.focus_handle();
        focus.focus(window, cx);
        Self {
            directory,
            palette,
            focus,
            selected: 0,
            pending_confirm: None,
            last_height: HEIGHT,
            on_close,
        }
    }

    pub fn window_options(display_id: DisplayId) -> WindowOptions {
        WindowOptions {
            app_id: Some("zenith-power-menu".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-power-menu".into(),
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

    fn trigger(&mut self, action: PowerAction, window: &mut Window, cx: &mut Context<Self>) {
        if action.needs_confirm() && self.pending_confirm != Some(action) {
            self.pending_confirm = Some(action);
            cx.notify();
            return;
        }
        let dir = self.directory.clone();
        self.close(window, cx);
        action.execute(&dir);
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        let key = event.keystroke.key.as_str();
        match key {
            "escape" => {
                if self.pending_confirm.take().is_some() {
                    cx.notify();
                } else {
                    self.close(window, cx);
                }
            }
            "up" | "k" => {
                self.pending_confirm = None;
                self.selected = self.selected.saturating_sub(1);
                cx.notify();
            }
            "down" | "j" => {
                self.pending_confirm = None;
                self.selected = (self.selected + 1).min(PowerAction::ALL.len() - 1);
                cx.notify();
            }
            "enter" => {
                let action = self
                    .pending_confirm
                    .unwrap_or(PowerAction::ALL[self.selected]);
                self.trigger(action, window, cx);
            }
            _ => {}
        }
    }
}

impl Render for PowerMenu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();

        let target_h = if self.pending_confirm.is_some() {
            312.
        } else {
            HEIGHT
        };
        if (target_h - self.last_height).abs() > 0.5 {
            self.last_height = target_h;
            window.resize(size(px(WIDTH), px(target_h)));
        }

        let header = div()
            .h(px(38.))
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
                            .text_color(rgb(palette.accent))
                            .child("\u{e8ac}"),
                    )
                    .child(
                        div()
                            .text_color(rgb(palette.fg))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child("Power"),
                    ),
            )
            .child(
                div()
                    .id("power-close")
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
            );

        let rows = PowerAction::ALL
            .into_iter()
            .enumerate()
            .map(|(idx, action)| {
                let pending = self.pending_confirm == Some(action);
                let focused = self.selected == idx && self.pending_confirm.is_none();
                let destructive = action.is_destructive();
                let icon_color = if pending || destructive {
                    palette.urgent
                } else {
                    palette.accent
                };

                div()
                    .flex()
                    .flex_col()
                    .when(idx == 2, |el| {
                        el.child(div().w_full().h(px(1.)).my(px(4.)).bg(rgb(palette.border)))
                    })
                    .child(
                        div()
                            .id(("power-action", idx))
                            .w_full()
                            .h(px(40.))
                            .px(px(10.))
                            .flex()
                            .items_center()
                            .justify_between()
                            .gap(px(10.))
                            .cursor_pointer()
                            .when(pending, |el| {
                                el.bg(rgb(palette.border))
                                    .border_1()
                                    .border_color(rgb(palette.urgent))
                            })
                            .when(!pending && focused, |el| el.bg(rgb(palette.border)))
                            .when(pointer_in && !pending, |el| {
                                el.hover(|s| s.bg(rgb(palette.border)))
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(move |view, _, window, cx| {
                                    view.selected = idx;
                                    view.trigger(action, window, cx);
                                }),
                            )
                            .child(
                                div()
                                    .flex()
                                    .items_center()
                                    .gap(px(10.))
                                    .child(
                                        div()
                                            .font_family("Material Symbols Rounded")
                                            .text_size(px(19.))
                                            .line_height(px(19.))
                                            .text_color(rgb(icon_color))
                                            .child(action.icon()),
                                    )
                                    .child(
                                        div()
                                            .flex()
                                            .flex_col()
                                            .child(
                                                div()
                                                    .text_size(px(13.))
                                                    .font_weight(FontWeight::MEDIUM)
                                                    .text_color(rgb(if pending {
                                                        palette.urgent
                                                    } else {
                                                        palette.fg
                                                    }))
                                                    .child(action.label()),
                                            )
                                            .child(
                                                div()
                                                    .text_size(px(10.))
                                                    .text_color(rgb(palette.muted))
                                                    .child(action.subtitle()),
                                            ),
                                    ),
                            )
                            .when(action.needs_confirm(), |el| {
                                el.child(
                                    div()
                                        .font_family("Material Symbols Rounded")
                                        .text_size(px(15.))
                                        .text_color(rgb(if pending {
                                            palette.urgent
                                        } else {
                                            palette.muted
                                        }))
                                        .child("\u{e5cc}"),
                                )
                            }),
                    )
            });

        let confirm_bar = self.pending_confirm.map(|action| {
            div()
                .w_full()
                .mt(px(6.))
                .pt(px(8.))
                .border_t_1()
                .border_color(rgb(palette.border))
                .flex()
                .items_center()
                .justify_between()
                .gap(px(8.))
                .child(
                    div()
                        .text_size(px(12.))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(rgb(palette.urgent))
                        .child(format!("{}?", action.label())),
                )
                .child(
                    div()
                        .flex()
                        .items_center()
                        .gap(px(6.))
                        .child(
                            div()
                                .id("power-confirm-cancel")
                                .h(px(28.))
                                .px(px(10.))
                                .flex()
                                .items_center()
                                .border_1()
                                .border_color(rgb(palette.border))
                                .text_size(px(12.))
                                .text_color(rgb(palette.muted))
                                .cursor_pointer()
                                .when(pointer_in, |el| {
                                    el.hover(|s| {
                                        s.bg(rgb(palette.border)).text_color(rgb(palette.fg))
                                    })
                                })
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| {
                                        view.pending_confirm = None;
                                        cx.notify();
                                    }),
                                )
                                .child("Cancel"),
                        )
                        .child(
                            div()
                                .id("power-confirm-ok")
                                .h(px(28.))
                                .px(px(12.))
                                .flex()
                                .items_center()
                                .bg(rgb(palette.urgent))
                                .text_color(rgb(palette.ink))
                                .text_size(px(12.))
                                .font_weight(FontWeight::SEMIBOLD)
                                .cursor_pointer()
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(move |view, _, window, cx| {
                                        let dir = view.directory.clone();
                                        view.close(window, cx);
                                        action.execute(&dir);
                                    }),
                                )
                                .child("Confirm"),
                        ),
                )
        });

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
                    .p(px(10.))
                    .flex()
                    .flex_col()
                    .gap(px(2.))
                    .children(rows)
                    .when_some(confirm_bar, |el, bar| el.child(bar)),
            )
    }
}
