use std::{fs, path::Path, rc::Rc, time::Duration};

use gpui::{
    App, Bounds, Context, DisplayId, FocusHandle, FontWeight, KeyDownEvent, MouseButton, Window,
    WindowBounds, WindowKind, WindowOptions, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, relative, rgb, size,
};

use crate::{Palette, command_output, launch};

pub const WIDTH: f32 = 344.;
pub const HEIGHT: f32 = 398.;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum SortBy {
    Cpu,
    Memory,
}

#[derive(Clone, Default)]
pub struct ProcEntry {
    pub name: String,
    pub cpu_pct: f32,
    pub rss_mib: u64,
}

#[derive(Clone, Default)]
pub struct ResourcesSnapshot {
    pub cpu_pct: u8,
    pub cpu_temp_c: Option<u8>,
    pub load_avg: String,
    pub uptime: String,
    pub ram_used_gib: f32,
    pub ram_total_gib: f32,
    pub ram_pct: u8,
    pub swap_used_gib: f32,
    pub swap_total_gib: f32,
    pub disk_used_gib: f32,
    pub disk_total_gib: f32,
    pub disk_pct: u8,
    pub top_cpu: Vec<ProcEntry>,
    pub top_mem: Vec<ProcEntry>,
}

pub struct ResourcesMenu {
    pub palette: Palette,
    focus: FocusHandle,
    sort_by: SortBy,
    prev_cpu: Option<(u64, u64)>,
    snapshot: ResourcesSnapshot,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl ResourcesMenu {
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
            sort_by: SortBy::Cpu,
            prev_cpu: read_cpu_totals(),
            snapshot: ResourcesSnapshot::default(),
            on_close,
        };
        menu.refresh(cx);
        cx.spawn(async move |this, cx| {
            loop {
                cx.background_executor().timer(Duration::from_secs(1)).await;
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
            app_id: Some("zenith-resources-menu".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-resources-menu".into(),
                anchor: Anchor::TOP | Anchor::RIGHT,
                layer: Layer::Overlay,
                exclusive_zone: None,
                exclusive_edge: None,
                margin: Some((px(6.), px(214.), px(0.), px(0.))),
                keyboard_interactivity: KeyboardInteractivity::OnDemand,
            }),
            ..Default::default()
        }
    }

    fn close(&self, window: &mut Window, cx: &mut App) {
        (self.on_close)(window, cx);
    }

    fn refresh(&mut self, cx: &mut Context<Self>) {
        let prev = self.prev_cpu;
        cx.spawn(async move |this, cx| {
            let (next_prev, snap) = cx
                .background_executor()
                .spawn(async move { sample_resources(prev) })
                .await;
            let _ = this.update(cx, |view, cx| {
                view.prev_cpu = next_prev;
                view.snapshot = snap;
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

    fn meter_card(
        &self,
        icon: &'static str,
        title: &'static str,
        pct: u8,
        primary_readout: String,
        secondary_readout: String,
    ) -> gpui::Div {
        let palette = self.palette;
        let fill_color = if pct >= 85 {
            palette.urgent
        } else {
            palette.accent
        };
        let ratio = (f32::from(pct.min(100)) / 100.).clamp(0., 1.);

        div()
            .w_full()
            .px(px(11.))
            .py(px(8.))
            .flex()
            .flex_col()
            .gap(px(6.))
            .border_1()
            .border_color(rgb(palette.border))
            .child(
                div()
                    .flex()
                    .items_center()
                    .justify_between()
                    .gap(px(8.))
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(7.))
                            .child(
                                div()
                                    .font_family("Material Symbols Rounded")
                                    .text_size(px(17.))
                                    .line_height(px(17.))
                                    .text_color(rgb(fill_color))
                                    .child(icon),
                            )
                            .child(
                                div()
                                    .text_size(px(13.))
                                    .font_weight(FontWeight::MEDIUM)
                                    .text_color(rgb(palette.fg))
                                    .child(title),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(8.))
                            .child(
                                div()
                                    .text_size(px(11.))
                                    .text_color(rgb(palette.muted))
                                    .child(secondary_readout),
                            )
                            .child(
                                div()
                                    .text_size(px(12.))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(rgb(fill_color))
                                    .child(primary_readout),
                            ),
                    ),
            )
            .child(
                div()
                    .w_full()
                    .h(px(6.))
                    .bg(rgb(palette.border))
                    .child(div().h_full().w(relative(ratio)).bg(rgb(fill_color))),
            )
    }
}

impl Render for ResourcesMenu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();
        let snap = &self.snapshot;

        let cpu_secondary = match (snap.cpu_temp_c, snap.load_avg.is_empty()) {
            (Some(temp), false) => format!("{temp}°C · load {}", snap.load_avg),
            (Some(temp), true) => format!("{temp}°C"),
            (None, false) => format!("load {}", snap.load_avg),
            (None, true) => String::new(),
        };
        let ram_secondary = if snap.swap_total_gib >= 0.1 {
            format!(
                "{:.1}/{:.1} GiB · swap {:.1}G",
                snap.ram_used_gib, snap.ram_total_gib, snap.swap_used_gib
            )
        } else {
            format!("{:.1}/{:.1} GiB", snap.ram_used_gib, snap.ram_total_gib)
        };
        let disk_secondary = format!("{:.0}/{:.0} GiB", snap.disk_used_gib, snap.disk_total_gib);

        let procs = match self.sort_by {
            SortBy::Cpu => &snap.top_cpu,
            SortBy::Memory => &snap.top_mem,
        };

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
                            .child("\u{e9e4}"),
                    )
                    .child(
                        div()
                            .text_color(rgb(palette.fg))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child("Resources"),
                    )
                    .when(!snap.uptime.is_empty(), |el| {
                        el.child(
                            div()
                                .text_size(px(11.))
                                .text_color(rgb(palette.muted))
                                .child(snap.uptime.clone()),
                        )
                    }),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .child(
                        div()
                            .id("res-open-btop")
                            .h(px(22.))
                            .px(px(8.))
                            .flex()
                            .items_center()
                            .gap(px(4.))
                            .border_1()
                            .border_color(rgb(palette.border))
                            .text_size(px(11.))
                            .text_color(rgb(palette.muted))
                            .cursor_pointer()
                            .when(pointer_in, |el| {
                                el.hover(|s| s.bg(rgb(palette.border)).text_color(rgb(palette.fg)))
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(|view, _, window, cx| {
                                    launch(
                                        "kitty",
                                        &["--class", "sway-task-manager", "-e", "btop"],
                                    );
                                    view.close(window, cx);
                                }),
                            )
                            .child(
                                div()
                                    .font_family("Material Symbols Rounded")
                                    .text_size(px(13.))
                                    .child("\u{eb8e}"),
                            )
                            .child("btop"),
                    )
                    .child(
                        div()
                            .id("res-close")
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

        let proc_header = div()
            .flex()
            .items_center()
            .justify_between()
            .pt(px(2.))
            .child(
                div()
                    .text_size(px(11.))
                    .font_weight(FontWeight::MEDIUM)
                    .text_color(rgb(palette.muted))
                    .child("Top Processes"),
            )
            .child(
                div()
                    .flex()
                    .border_1()
                    .border_color(rgb(palette.border))
                    .children(
                        [(SortBy::Cpu, "CPU"), (SortBy::Memory, "RAM")]
                            .into_iter()
                            .enumerate()
                            .map(|(idx, (mode, label))| {
                                let active = self.sort_by == mode;
                                div()
                                    .id(("res-sort", idx))
                                    .h(px(20.))
                                    .px(px(8.))
                                    .flex()
                                    .items_center()
                                    .when(idx > 0, |el| {
                                        el.border_l_1().border_color(rgb(palette.border))
                                    })
                                    .bg(rgb(if active { palette.accent } else { palette.bg }))
                                    .text_size(px(10.))
                                    .font_weight(if active {
                                        FontWeight::SEMIBOLD
                                    } else {
                                        FontWeight::NORMAL
                                    })
                                    .text_color(rgb(if active {
                                        palette.ink
                                    } else {
                                        palette.muted
                                    }))
                                    .cursor_pointer()
                                    .on_mouse_down(
                                        MouseButton::Left,
                                        cx.listener(move |view, _, _, cx| {
                                            view.sort_by = mode;
                                            cx.notify();
                                        }),
                                    )
                                    .child(label)
                            }),
                    ),
            );

        let proc_list = div()
            .flex()
            .flex_col()
            .border_1()
            .border_color(rgb(palette.border))
            .children(procs.iter().take(4).enumerate().map(|(idx, proc_item)| {
                let cpu_txt = format!("{:.1}%", proc_item.cpu_pct);
                let mem_txt = if proc_item.rss_mib >= 1024 {
                    format!("{:.1}G", proc_item.rss_mib as f32 / 1024.)
                } else {
                    format!("{}M", proc_item.rss_mib)
                };
                div()
                    .h(px(28.))
                    .px(px(10.))
                    .flex()
                    .items_center()
                    .justify_between()
                    .when(idx > 0, |el| {
                        el.border_t_1().border_color(rgb(palette.border))
                    })
                    .child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .truncate()
                            .text_size(px(12.))
                            .text_color(rgb(palette.fg))
                            .child(proc_item.name.clone()),
                    )
                    .child(
                        div()
                            .flex()
                            .items_center()
                            .gap(px(10.))
                            .flex_shrink_0()
                            .child(
                                div()
                                    .w(px(42.))
                                    .flex()
                                    .justify_end()
                                    .text_size(px(11.))
                                    .text_color(rgb(if self.sort_by == SortBy::Cpu {
                                        palette.accent
                                    } else {
                                        palette.muted
                                    }))
                                    .child(cpu_txt),
                            )
                            .child(
                                div()
                                    .w(px(44.))
                                    .flex()
                                    .justify_end()
                                    .text_size(px(11.))
                                    .text_color(rgb(if self.sort_by == SortBy::Memory {
                                        palette.accent
                                    } else {
                                        palette.muted
                                    }))
                                    .child(mem_txt),
                            ),
                    )
            }));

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
                    .child(self.meter_card(
                        "\u{e322}",
                        "CPU",
                        snap.cpu_pct,
                        format!("{}%", snap.cpu_pct),
                        cpu_secondary,
                    ))
                    .child(self.meter_card(
                        "\u{f7a3}",
                        "Memory",
                        snap.ram_pct,
                        format!("{}%", snap.ram_pct),
                        ram_secondary,
                    ))
                    .child(self.meter_card(
                        "\u{e1db}",
                        "Disk /",
                        snap.disk_pct,
                        format!("{}%", snap.disk_pct),
                        disk_secondary,
                    ))
                    .child(proc_header)
                    .child(proc_list),
            )
    }
}

fn read_cpu_totals() -> Option<(u64, u64)> {
    let stat = fs::read_to_string("/proc/stat").ok()?;
    let values = stat
        .lines()
        .next()?
        .split_whitespace()
        .skip(1)
        .take(8)
        .map(str::parse::<u64>)
        .collect::<Result<Vec<_>, _>>()
        .ok()?;
    let idle = values.get(3)? + values.get(4)?;
    Some((values.iter().sum(), idle))
}

fn read_cpu_temp() -> Option<u8> {
    let mut best: Option<u8> = None;
    for entry in fs::read_dir(Path::new("/sys/class/thermal"))
        .into_iter()
        .flatten()
        .flatten()
    {
        let zone = entry.path();
        let kind = fs::read_to_string(zone.join("type")).unwrap_or_default();
        let kind = kind.trim();
        let Some(temp_mc) = fs::read_to_string(zone.join("temp"))
            .ok()
            .and_then(|v| v.trim().parse::<i64>().ok())
        else {
            continue;
        };
        if temp_mc <= 0 {
            continue;
        }
        let temp_c = (temp_mc / 1000).clamp(0, 150) as u8;
        if kind == "x86_pkg_temp" || kind == "TCPU" {
            return Some(temp_c);
        }
        best = best.or(Some(temp_c));
    }
    best
}

fn read_uptime() -> String {
    let Ok(raw) = fs::read_to_string("/proc/uptime") else {
        return String::new();
    };
    let Some(secs) = raw
        .split_whitespace()
        .next()
        .and_then(|v| v.parse::<f64>().ok())
        .map(|v| v as u64)
    else {
        return String::new();
    };
    let hours = secs / 3600;
    let mins = (secs % 3600) / 60;
    if hours > 0 {
        format!("up {hours}h {mins}m")
    } else {
        format!("up {mins}m")
    }
}

fn read_procs(sort_flag: &str) -> Vec<ProcEntry> {
    let Some(raw) = command_output(
        "ps",
        &["-eo", "%cpu,rss,comm", "--sort", sort_flag, "--no-headers"],
    ) else {
        return Vec::new();
    };
    raw.lines()
        .take(4)
        .filter_map(|line| {
            let mut tokens = line.split_whitespace();
            let cpu_pct = tokens.next()?.parse::<f32>().ok()?;
            let rss_kb = tokens.next()?.parse::<u64>().ok()?;
            let name = tokens.collect::<Vec<_>>().join(" ");
            (!name.is_empty()).then_some(ProcEntry {
                name,
                cpu_pct,
                rss_mib: rss_kb / 1024,
            })
        })
        .collect()
}

fn sample_resources(prev: Option<(u64, u64)>) -> (Option<(u64, u64)>, ResourcesSnapshot) {
    let current = read_cpu_totals();
    let cpu_pct = match (prev, current) {
        (Some((pt, pi)), Some((ct, ci))) => {
            let elapsed = ct.saturating_sub(pt);
            let busy = elapsed.saturating_sub(ci.saturating_sub(pi));
            if elapsed > 0 {
                ((busy as f64 / elapsed as f64) * 100.)
                    .round()
                    .clamp(0., 100.) as u8
            } else {
                0
            }
        }
        _ => 0,
    };

    let meminfo = fs::read_to_string("/proc/meminfo").unwrap_or_default();
    let mem_kb = |key: &str| -> f64 {
        meminfo
            .lines()
            .find_map(|l| l.strip_prefix(key))
            .and_then(|v| v.split_whitespace().next())
            .and_then(|v| v.parse::<u64>().ok())
            .unwrap_or(0) as f64
    };
    let mem_total_kb = mem_kb("MemTotal:");
    let mem_avail_kb = mem_kb("MemAvailable:");
    let mem_used_kb = (mem_total_kb - mem_avail_kb).max(0.);
    let ram_pct = if mem_total_kb > 0. {
        ((mem_used_kb / mem_total_kb) * 100.)
            .round()
            .clamp(0., 100.) as u8
    } else {
        0
    };
    let swap_total_kb = mem_kb("SwapTotal:");
    let swap_free_kb = mem_kb("SwapFree:");
    let swap_used_kb = (swap_total_kb - swap_free_kb).max(0.);

    let mut disk_used_gib = 0.;
    let mut disk_total_gib = 0.;
    let mut disk_pct = 0;
    if let Some(df) = command_output("df", &["-B1", "-P", "/"])
        && let Some(line) = df.lines().nth(1)
    {
        let cols: Vec<_> = line.split_whitespace().collect();
        if cols.len() >= 5 {
            let total = cols[1].parse::<f64>().unwrap_or(0.);
            let used = cols[2].parse::<f64>().unwrap_or(0.);
            disk_total_gib = (total / (1024. * 1024. * 1024.)) as f32;
            disk_used_gib = (used / (1024. * 1024. * 1024.)) as f32;
            disk_pct = cols[4].trim_end_matches('%').parse::<u8>().unwrap_or(0);
        }
    }

    let load_avg = fs::read_to_string("/proc/loadavg")
        .ok()
        .and_then(|s| {
            let parts: Vec<_> = s.split_whitespace().take(2).collect();
            (parts.len() == 2).then(|| format!("{} {}", parts[0], parts[1]))
        })
        .unwrap_or_default();

    let snap = ResourcesSnapshot {
        cpu_pct,
        cpu_temp_c: read_cpu_temp(),
        load_avg,
        uptime: read_uptime(),
        ram_used_gib: (mem_used_kb / (1024. * 1024.)) as f32,
        ram_total_gib: (mem_total_kb / (1024. * 1024.)) as f32,
        ram_pct,
        swap_used_gib: (swap_used_kb / (1024. * 1024.)) as f32,
        swap_total_gib: (swap_total_kb / (1024. * 1024.)) as f32,
        disk_used_gib,
        disk_total_gib,
        disk_pct,
        top_cpu: read_procs("-pcpu"),
        top_mem: read_procs("-rss"),
    };
    (current, snap)
}
