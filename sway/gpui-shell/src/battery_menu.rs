use std::{fs, path::Path, rc::Rc, time::Duration};

use gpui::{
    App, Bounds, Context, DisplayId, FocusHandle, FontWeight, KeyDownEvent, MouseButton, Window,
    WindowBounds, WindowKind, WindowOptions, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, relative, rgb, size,
};

use crate::{Palette, command_output, status::Profile, sway};

pub const WIDTH: f32 = 316.;
pub const HEIGHT: f32 = 304.;

#[derive(Clone, Default)]
pub struct BatterySnapshot {
    pub present: bool,
    pub capacity_pct: u8,
    pub state_label: String,
    pub charging: bool,
    pub on_ac: bool,
    pub power_w: f32,
    pub eta: Option<String>,
    pub energy_now_wh: f32,
    pub energy_full_wh: f32,
    pub health_pct: Option<u8>,
    pub cycle_count: Option<u32>,
    pub threshold_pct: Option<u8>,
    pub voltage_v: Option<f32>,
    pub profile: Option<Profile>,
}

pub struct BatteryMenu {
    pub palette: Palette,
    focus: FocusHandle,
    snap: BatterySnapshot,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl BatteryMenu {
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
            snap: query_battery(),
            on_close,
        };
        menu.refresh(cx);
        cx.spawn(async move |this, cx| {
            loop {
                cx.background_executor().timer(Duration::from_secs(2)).await;
                if this.update(cx, |view, cx| view.refresh(cx)).is_err() {
                    break;
                }
            }
        })
        .detach();
        menu
    }

    pub fn window_options(display_id: DisplayId) -> WindowOptions {
        WindowOptions {
            app_id: Some("zenith-battery-menu".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-battery-menu".into(),
                anchor: Anchor::TOP | Anchor::RIGHT,
                layer: Layer::Overlay,
                exclusive_zone: None,
                exclusive_edge: None,
                margin: Some((px(6.), px(142.), px(0.), px(0.))),
                keyboard_interactivity: KeyboardInteractivity::OnDemand,
            }),
            ..Default::default()
        }
    }

    fn close(&self, window: &mut Window, cx: &mut App) {
        (self.on_close)(window, cx);
    }

    fn refresh(&mut self, cx: &mut Context<Self>) {
        cx.spawn(async move |this, cx| {
            let snap = cx
                .background_executor()
                .spawn(async move { query_battery() })
                .await;
            let _ = this.update(cx, |view, cx| {
                view.snap = snap;
                cx.notify();
            });
        })
        .detach();
    }

    fn set_profile(&self, cli_arg: &'static str, cx: &mut Context<Self>) {
        cx.spawn(async move |this, cx| {
            let snap = cx
                .background_executor()
                .spawn(async move {
                    let _ = command_output("powerprofilesctl", &["set", cli_arg]);
                    sway::refresh_status();
                    query_battery()
                })
                .await;
            let _ = this.update(cx, |view, cx| {
                view.snap = snap;
                cx.notify();
            });
        })
        .detach();
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        if event.keystroke.key.as_str() == "escape" {
            self.close(window, cx);
        }
    }

    fn stat_cell(&self, label: &'static str, value: String) -> gpui::Div {
        let palette = self.palette;
        div()
            .flex_1()
            .px(px(10.))
            .py(px(7.))
            .border_1()
            .border_color(rgb(palette.border))
            .flex()
            .flex_col()
            .gap(px(2.))
            .child(
                div()
                    .text_size(px(10.))
                    .text_color(rgb(palette.muted))
                    .child(label),
            )
            .child(
                div()
                    .text_size(px(12.))
                    .font_weight(FontWeight::MEDIUM)
                    .text_color(rgb(palette.fg))
                    .truncate()
                    .child(value),
            )
    }
}

impl Render for BatteryMenu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();
        let snap = &self.snap;

        let header_icon = if !snap.present || snap.on_ac {
            "\u{e63c}"
        } else if snap.charging {
            "\u{e1a3}"
        } else {
            "\u{e1a4}"
        };
        let status_badge = if !snap.present || snap.on_ac {
            "On AC"
        } else {
            "On Battery"
        };

        let low = snap.present && !snap.charging && !snap.on_ac && snap.capacity_pct <= 15;
        let bar_color = if low { palette.urgent } else { palette.accent };
        let ratio = (f32::from(snap.capacity_pct.min(100)) / 100.).clamp(0., 1.);

        let subtitle = if !snap.present {
            "Running on AC power".to_owned()
        } else if let Some(eta) = &snap.eta {
            format!("{} · {eta}", snap.state_label)
        } else if snap.on_ac
            && let Some(limit) = snap.threshold_pct
            && snap.capacity_pct >= limit
        {
            format!("Plugged in · {limit}% limit")
        } else {
            snap.state_label.clone()
        };

        let power_badge = if snap.power_w >= 0.1 {
            format!("{:.1} W", snap.power_w)
        } else {
            "0.0 W".to_owned()
        };

        let profile_row = div()
            .w_full()
            .h(px(32.))
            .flex()
            .border_1()
            .border_color(rgb(palette.border))
            .children(
                [
                    ("bat-prof-saver", Profile::Saver, "power-saver", "Saver"),
                    (
                        "bat-prof-balanced",
                        Profile::Balanced,
                        "balanced",
                        "Balanced",
                    ),
                    ("bat-prof-perf", Profile::Performance, "performance", "Perf"),
                ]
                .into_iter()
                .enumerate()
                .map(|(idx, (id, kind, cli_arg, label))| {
                    let active = snap.profile == Some(kind);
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
                            cx.listener(move |view, _, _, cx| view.set_profile(cli_arg, cx)),
                        )
                        .child(label)
                }),
            );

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
                            .text_color(rgb(bar_color))
                            .child(header_icon),
                    )
                    .child(
                        div()
                            .text_color(rgb(palette.fg))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child("Battery"),
                    )
                    .child(
                        div()
                            .px(px(6.))
                            .py(px(1.))
                            .bg(rgb(palette.border))
                            .text_size(px(10.))
                            .text_color(rgb(palette.muted))
                            .child(status_badge),
                    ),
            )
            .child(
                div()
                    .id("bat-close")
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

        let hero = div()
            .w_full()
            .p(px(12.))
            .flex()
            .flex_col()
            .gap(px(8.))
            .border_1()
            .border_color(rgb(palette.border))
            .child(
                div()
                    .flex()
                    .items_baseline()
                    .justify_between()
                    .child(
                        div()
                            .flex()
                            .items_baseline()
                            .gap(px(8.))
                            .child(
                                div()
                                    .text_size(px(26.))
                                    .line_height(px(28.))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(rgb(bar_color))
                                    .child(if snap.present {
                                        format!("{}%", snap.capacity_pct)
                                    } else {
                                        "AC".to_owned()
                                    }),
                            )
                            .child(
                                div()
                                    .text_size(px(11.))
                                    .text_color(rgb(palette.muted))
                                    .child(subtitle),
                            ),
                    )
                    .when(snap.present, |el| {
                        el.child(
                            div()
                                .text_size(px(11.))
                                .text_color(rgb(palette.muted))
                                .child(power_badge),
                        )
                    }),
            )
            .when(snap.present, |el| {
                el.child(
                    div()
                        .w_full()
                        .h(px(7.))
                        .bg(rgb(palette.border))
                        .child(div().h_full().w(relative(ratio)).bg(rgb(bar_color))),
                )
            });

        let energy_val = if snap.energy_full_wh > 0. {
            format!("{:.1} / {:.1} Wh", snap.energy_now_wh, snap.energy_full_wh)
        } else {
            "--".to_owned()
        };
        let health_val = snap
            .health_pct
            .map_or_else(|| "--".to_owned(), |h| format!("{h}%"));
        let cycles_val = snap
            .cycle_count
            .map_or_else(|| "--".to_owned(), |c| c.to_string());
        let right_bottom = match (snap.threshold_pct, snap.voltage_v) {
            (Some(lim), _) => ("Charge Limit", format!("{lim}% max")),
            (None, Some(v)) => ("Voltage", format!("{v:.2} V")),
            (None, None) => ("Condition", "Normal".to_owned()),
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
                    .p(px(14.))
                    .flex()
                    .flex_col()
                    .gap(px(8.))
                    .child(hero)
                    .child(
                        div()
                            .flex()
                            .gap(px(8.))
                            .child(self.stat_cell("Energy", energy_val))
                            .child(self.stat_cell("Health", health_val)),
                    )
                    .child(
                        div()
                            .flex()
                            .gap(px(8.))
                            .child(self.stat_cell("Cycles", cycles_val))
                            .child(self.stat_cell(right_bottom.0, right_bottom.1)),
                    )
                    .when(snap.profile.is_some(), |el| el.child(profile_row)),
            )
    }
}

fn read_u64(path: &Path, name: &str) -> Option<u64> {
    fs::read_to_string(path.join(name))
        .ok()
        .and_then(|v| v.trim().parse::<u64>().ok())
}

fn format_eta(hours: f64, suffix: &str) -> Option<String> {
    if !hours.is_finite() || hours <= 0. || hours > 48. {
        return None;
    }
    let total_mins = (hours * 60.).round() as u64;
    let h = total_mins / 60;
    let m = total_mins % 60;
    Some(if h > 0 {
        format!("{h}h {m:02}m {suffix}")
    } else {
        format!("{m}m {suffix}")
    })
}

fn query_battery() -> BatterySnapshot {
    let supply = Path::new("/sys/class/power_supply");
    let mut on_ac = false;
    let mut batteries = Vec::new();
    for entry in fs::read_dir(supply).into_iter().flatten().flatten() {
        let p = entry.path();
        let kind = fs::read_to_string(p.join("type")).unwrap_or_default();
        match kind.trim() {
            "Mains" => {
                if read_u64(&p, "online") == Some(1) {
                    on_ac = true;
                }
            }
            "Battery" => batteries.push(p),
            _ => {}
        }
    }
    batteries.sort();

    let profile = command_output("powerprofilesctl", &["get"]).map(|raw| match raw.trim() {
        "power-saver" => Profile::Saver,
        "performance" => Profile::Performance,
        _ => Profile::Balanced,
    });

    let Some(bat) = batteries.first() else {
        return BatterySnapshot {
            on_ac,
            profile,
            state_label: "AC Power".to_owned(),
            ..BatterySnapshot::default()
        };
    };

    let capacity_pct = read_u64(bat, "capacity").unwrap_or(0).min(100) as u8;
    let status_raw = fs::read_to_string(bat.join("status")).unwrap_or_default();
    let state_label = status_raw.trim().to_owned();
    let charging = state_label == "Charging";

    let power_uw = read_u64(bat, "power_now").or_else(|| {
        read_u64(bat, "current_now")
            .zip(read_u64(bat, "voltage_now"))
            .map(|(i, v)| (i.saturating_mul(v)) / 1_000_000)
    });
    let power_w = power_uw.map_or(0., |uw| uw as f32 / 1_000_000.);

    let energy_now_uw = read_u64(bat, "energy_now").unwrap_or(0);
    let energy_full_uw = read_u64(bat, "energy_full").unwrap_or(0);
    let energy_design_uw = read_u64(bat, "energy_full_design").unwrap_or(0);

    let health_pct = (energy_design_uw > 0 && energy_full_uw > 0).then(|| {
        ((energy_full_uw as f64 / energy_design_uw as f64) * 100.)
            .round()
            .clamp(1., 100.) as u8
    });

    let eta = power_uw.filter(|&p| p > 100_000).and_then(|p| {
        if charging && energy_full_uw > energy_now_uw {
            format_eta(
                (energy_full_uw - energy_now_uw) as f64 / p as f64,
                "to full",
            )
        } else if state_label == "Discharging" && energy_now_uw > 0 {
            format_eta(energy_now_uw as f64 / p as f64, "left")
        } else {
            None
        }
    });

    BatterySnapshot {
        present: true,
        capacity_pct,
        state_label,
        charging,
        on_ac,
        power_w,
        eta,
        energy_now_wh: energy_now_uw as f32 / 1_000_000.,
        energy_full_wh: energy_full_uw as f32 / 1_000_000.,
        health_pct,
        cycle_count: read_u64(bat, "cycle_count").map(|c| c as u32),
        threshold_pct: read_u64(bat, "charge_control_end_threshold").map(|t| t as u8),
        voltage_v: read_u64(bat, "voltage_now").map(|uv| uv as f32 / 1_000_000.),
        profile,
    }
}
