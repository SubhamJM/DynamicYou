use std::{rc::Rc, time::Duration};

use chrono::{Datelike, Days, Local, NaiveDate};
use gpui::{
    App, Bounds, Context, DisplayId, FocusHandle, FontWeight, KeyDownEvent, MouseButton,
    ScrollEvent, Window, WindowBounds, WindowKind, WindowOptions, div,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, rgb, size,
};

use crate::Palette;

pub const WIDTH: f32 = 316.;
pub const HEIGHT: f32 = 318.;

#[derive(Clone, Copy)]
struct CalendarCell {
    date: NaiveDate,
    in_month: bool,
    is_today: bool,
}

pub struct ClockMenu {
    pub palette: Palette,
    focus: FocusHandle,
    view_year: i32,
    view_month: u32,
    last_height: f32,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl ClockMenu {
    pub fn new(
        palette: Palette,
        on_close: Rc<dyn Fn(&mut Window, &mut App)>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> Self {
        let focus = cx.focus_handle();
        focus.focus(window, cx);
        let today = Local::now().date_naive();
        cx.spawn(async move |this, cx| {
            loop {
                cx.background_executor().timer(Duration::from_secs(1)).await;
                if this.update(cx, |_, cx| cx.notify()).is_err() {
                    break;
                }
            }
        })
        .detach();
        Self {
            palette,
            focus,
            view_year: today.year(),
            view_month: today.month(),
            last_height: HEIGHT,
            on_close,
        }
    }

    pub fn window_options(display_id: DisplayId) -> WindowOptions {
        WindowOptions {
            app_id: Some("zenith-clock-menu".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-clock-menu".into(),
                anchor: Anchor::TOP,
                layer: Layer::Overlay,
                exclusive_zone: None,
                exclusive_edge: None,
                margin: Some((px(6.), px(0.), px(0.), px(0.))),
                keyboard_interactivity: KeyboardInteractivity::OnDemand,
            }),
            ..Default::default()
        }
    }

    fn close(&self, window: &mut Window, cx: &mut App) {
        (self.on_close)(window, cx);
    }

    fn step_month(&mut self, delta: i32, cx: &mut Context<Self>) {
        let total_months = self.view_year * 12 + (self.view_month as i32 - 1) + delta;
        self.view_year = total_months.div_euclid(12);
        self.view_month = (total_months.rem_euclid(12) + 1) as u32;
        cx.notify();
    }

    fn jump_today(&mut self, cx: &mut Context<Self>) {
        let today = Local::now().date_naive();
        self.view_year = today.year();
        self.view_month = today.month();
        cx.notify();
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        match event.keystroke.key.as_str() {
            "escape" => self.close(window, cx),
            "left" => self.step_month(-1, cx),
            "right" => self.step_month(1, cx),
            "t" | "home" => self.jump_today(cx),
            _ => {}
        }
    }
}

impl Render for ClockMenu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();
        let now = Local::now();
        let today = now.date_naive();
        let showing_current_month =
            self.view_year == today.year() && self.view_month == today.month();

        let (month_label, weeks) = build_calendar(self.view_year, self.view_month, today);
        let rows = weeks.len() as f32;
        let target_h = 38. + 54. + 28. + 30. + 22. + rows * 30. + (rows - 1.).max(0.) * 3.;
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
                            .child("\u{ebcc}"),
                    )
                    .child(
                        div()
                            .text_color(rgb(palette.fg))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child(now.format("%A, %b %-d").to_string()),
                    ),
            )
            .child(
                div()
                    .flex()
                    .items_center()
                    .gap(px(6.))
                    .when(!showing_current_month, |el| {
                        el.child(
                            div()
                                .id("clock-today-btn")
                                .h(px(22.))
                                .px(px(8.))
                                .flex()
                                .items_center()
                                .border_1()
                                .border_color(rgb(palette.accent))
                                .text_size(px(11.))
                                .font_weight(FontWeight::MEDIUM)
                                .text_color(rgb(palette.accent))
                                .cursor_pointer()
                                .when(pointer_in, |el| {
                                    el.hover(|s| {
                                        s.bg(rgb(palette.accent)).text_color(rgb(palette.ink))
                                    })
                                })
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| view.jump_today(cx)),
                                )
                                .child("Today"),
                        )
                    })
                    .child(
                        div()
                            .id("clock-close")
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

        let hero_time = div()
            .px(px(14.))
            .py(px(10.))
            .flex()
            .items_center()
            .justify_between()
            .border_b_1()
            .border_color(rgb(palette.border))
            .child(
                div()
                    .flex()
                    .items_baseline()
                    .gap(px(4.))
                    .child(
                        div()
                            .text_size(px(26.))
                            .line_height(px(28.))
                            .font_weight(FontWeight::SEMIBOLD)
                            .text_color(rgb(palette.fg))
                            .child(now.format("%H:%M").to_string()),
                    )
                    .child(
                        div()
                            .text_size(px(14.))
                            .line_height(px(18.))
                            .text_color(rgb(palette.accent))
                            .child(now.format(":%S").to_string()),
                    ),
            )
            .child(
                div()
                    .flex()
                    .flex_col()
                    .items_end()
                    .child(
                        div()
                            .text_size(px(11.))
                            .font_weight(FontWeight::MEDIUM)
                            .text_color(rgb(palette.muted))
                            .child(format!("Week {}", now.iso_week().week())),
                    )
                    .child(
                        div()
                            .text_size(px(11.))
                            .text_color(rgb(palette.muted))
                            .child(now.format("%Y").to_string()),
                    ),
            );

        let month_nav = div()
            .h(px(30.))
            .flex()
            .items_center()
            .justify_between()
            .child(
                div()
                    .id("cal-prev")
                    .size(px(26.))
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .font_family("Material Symbols Rounded")
                    .text_size(px(18.))
                    .text_color(rgb(palette.muted))
                    .when(pointer_in, |el| {
                        el.hover(|s| s.bg(rgb(palette.border)).text_color(rgb(palette.fg)))
                    })
                    .on_mouse_down(
                        MouseButton::Left,
                        cx.listener(|view, _, _, cx| view.step_month(-1, cx)),
                    )
                    .child("\u{e5cb}"),
            )
            .child(
                div()
                    .text_size(px(13.))
                    .font_weight(FontWeight::SEMIBOLD)
                    .text_color(rgb(palette.fg))
                    .child(month_label),
            )
            .child(
                div()
                    .id("cal-next")
                    .size(px(26.))
                    .flex()
                    .items_center()
                    .justify_center()
                    .cursor_pointer()
                    .font_family("Material Symbols Rounded")
                    .text_size(px(18.))
                    .text_color(rgb(palette.muted))
                    .when(pointer_in, |el| {
                        el.hover(|s| s.bg(rgb(palette.border)).text_color(rgb(palette.fg)))
                    })
                    .on_mouse_down(
                        MouseButton::Left,
                        cx.listener(|view, _, _, cx| view.step_month(1, cx)),
                    )
                    .child("\u{e5cc}"),
            );

        let weekdays = div().h(px(22.)).flex().items_center().children(
            ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                .into_iter()
                .map(|d| {
                    div()
                        .flex_1()
                        .flex()
                        .items_center()
                        .justify_center()
                        .text_size(px(11.))
                        .font_weight(FontWeight::MEDIUM)
                        .text_color(rgb(palette.muted))
                        .child(d)
                }),
        );

        let grid = div()
            .flex()
            .flex_col()
            .gap(px(3.))
            .on_scroll(cx.listener(|view, event: &ScrollEvent, _, cx| {
                let y = event.delta.pixel_delta(px(30.)).y;
                if y > px(0.) {
                    view.step_month(-1, cx);
                } else if y < px(0.) {
                    view.step_month(1, cx);
                }
            }))
            .children(weeks.into_iter().map(|week| {
                div()
                    .flex()
                    .gap(px(2.))
                    .children(week.into_iter().map(|cell| {
                        let fg = if cell.is_today {
                            palette.ink
                        } else if cell.in_month {
                            palette.fg
                        } else {
                            palette.muted
                        };
                        div()
                            .flex_1()
                            .h(px(30.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .when(cell.is_today, |el| el.bg(rgb(palette.accent)))
                            .text_size(px(12.))
                            .when(cell.is_today, |el| el.font_weight(FontWeight::SEMIBOLD))
                            .text_color(rgb(fg))
                            .child(cell.date.day().to_string())
                    }))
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
            .child(hero_time)
            .child(
                div()
                    .flex_1()
                    .p(px(14.))
                    .flex()
                    .flex_col()
                    .gap(px(6.))
                    .child(month_nav)
                    .child(weekdays)
                    .child(grid),
            )
    }
}

fn build_calendar(year: i32, month: u32, today: NaiveDate) -> (String, Vec<Vec<CalendarCell>>) {
    let first = NaiveDate::from_ymd_opt(year, month, 1).expect("valid month");
    let next_first = if month == 12 {
        NaiveDate::from_ymd_opt(year + 1, 1, 1)
    } else {
        NaiveDate::from_ymd_opt(year, month + 1, 1)
    }
    .expect("valid next month");
    let leading = u64::from(first.weekday().num_days_from_monday());
    let days_in_month = (next_first - first).num_days() as u64;
    let total_cells = (leading + days_in_month).div_ceil(7) * 7;
    let start = first.checked_sub_days(Days::new(leading)).unwrap_or(first);

    let mut weeks = Vec::with_capacity((total_cells / 7) as usize);
    let mut current_week = Vec::with_capacity(7);
    for offset in 0..total_cells {
        let date = start.checked_add_days(Days::new(offset)).unwrap_or(start);
        current_week.push(CalendarCell {
            date,
            in_month: date.year() == year && date.month() == month,
            is_today: date == today,
        });
        if current_week.len() == 7 {
            weeks.push(current_week);
            current_week = Vec::with_capacity(7);
        }
    }
    (first.format("%B %Y").to_string(), weeks)
}
