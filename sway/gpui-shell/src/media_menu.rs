use std::{cell::RefCell, fs, path::PathBuf, process::Command, rc::Rc, sync::Arc, time::Duration};

use gpui::{
    App, Bounds, Context, DisplayId, FocusHandle, FontWeight, KeyDownEvent, MouseButton, ObjectFit,
    Pixels, RenderImage, ScrollEvent, Window, WindowBounds, WindowKind, WindowOptions, canvas, div,
    img,
    layer_shell::{Anchor, KeyboardInteractivity, Layer, LayerShellOptions},
    point,
    prelude::*,
    px, relative, rgb, size,
};

use crate::{Palette, command_output, preview::decode_render_image};

pub const WIDTH: f32 = 340.;
pub const HEIGHT: f32 = 224.;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum LoopMode {
    None,
    Track,
    Playlist,
}

#[derive(Clone, Default)]
pub struct MediaState {
    pub players: Vec<String>,
    pub player: Option<String>,
    pub playing: bool,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub art_url: String,
    pub position_us: u64,
    pub length_us: u64,
    pub shuffle: Option<bool>,
    pub loop_mode: Option<LoopMode>,
}

pub struct MediaMenu {
    pub palette: Palette,
    focus: FocusHandle,
    selected_player: Option<String>,
    state: MediaState,
    art_url_loaded: String,
    art_image: Option<Arc<RenderImage>>,
    seek_bounds: Rc<RefCell<Option<Bounds<Pixels>>>>,
    last_height: f32,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl MediaMenu {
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
            selected_player: None,
            state: MediaState::default(),
            art_url_loaded: String::new(),
            art_image: None,
            seek_bounds: Rc::new(RefCell::new(None)),
            last_height: HEIGHT,
            on_close,
        };
        menu.refresh(cx);
        cx.spawn(async move |this, cx| {
            loop {
                cx.background_executor().timer(Duration::from_secs(1)).await;
                let alive = this
                    .update(cx, |view, cx| {
                        view.refresh(cx);
                    })
                    .is_ok();
                if !alive {
                    break;
                }
            }
        })
        .detach();
        menu
    }

    pub fn window_options(display_id: DisplayId) -> WindowOptions {
        WindowOptions {
            app_id: Some("zenith-media-menu".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-media-menu".into(),
                anchor: Anchor::TOP | Anchor::LEFT,
                layer: Layer::Overlay,
                exclusive_zone: None,
                exclusive_edge: None,
                margin: Some((px(6.), px(0.), px(0.), px(46.))),
                keyboard_interactivity: KeyboardInteractivity::OnDemand,
            }),
            ..Default::default()
        }
    }

    fn close(&self, window: &mut Window, cx: &mut App) {
        (self.on_close)(window, cx);
    }

    fn refresh(&mut self, cx: &mut Context<Self>) {
        let selected = self.selected_player.clone();
        cx.spawn(async move |this, cx| {
            let state = cx
                .background_executor()
                .spawn(async move { query_media(selected.as_deref()) })
                .await;
            let _ = this.update(cx, |view, cx| {
                view.selected_player = state.player.clone();
                let next_art_url = state.art_url.clone();
                view.state = state;
                if next_art_url != view.art_url_loaded {
                    view.load_artwork(next_art_url, cx);
                }
                cx.notify();
            });
        })
        .detach();
    }

    fn load_artwork(&mut self, art_url: String, cx: &mut Context<Self>) {
        self.art_url_loaded = art_url.clone();
        if art_url.is_empty() {
            self.art_image = None;
            return;
        }
        cx.spawn(async move |this, cx| {
            let url_for_fetch = art_url.clone();
            let decoded = cx
                .background_executor()
                .spawn(async move { fetch_art(&url_for_fetch) })
                .await;
            let _ = this.update(cx, |view, cx| {
                if view.art_url_loaded == art_url {
                    view.art_image = decoded;
                    cx.notify();
                }
            });
        })
        .detach();
    }

    fn run_player_cmd(&self, args: Vec<String>, cx: &mut Context<Self>) {
        let player = self.state.player.clone();
        cx.spawn(async move |this, cx| {
            let selected = player.clone();
            let state = cx
                .background_executor()
                .spawn(async move {
                    let mut full_args: Vec<String> = Vec::new();
                    if let Some(p) = &selected {
                        full_args.push("-p".into());
                        full_args.push(p.clone());
                    }
                    full_args.extend(args);
                    let refs: Vec<&str> = full_args.iter().map(String::as_str).collect();
                    let _ = Command::new("playerctl").args(&refs).output();
                    query_media(selected.as_deref())
                })
                .await;
            let _ = this.update(cx, |view, cx| {
                let next_art = state.art_url.clone();
                view.state = state;
                if next_art != view.art_url_loaded {
                    view.load_artwork(next_art, cx);
                }
                cx.notify();
            });
        })
        .detach();
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        match event.keystroke.key.as_str() {
            "escape" => self.close(window, cx),
            "space" => self.run_player_cmd(vec!["play-pause".into()], cx),
            "left" => self.run_player_cmd(vec!["position".into(), "5-".into()], cx),
            "right" => self.run_player_cmd(vec!["position".into(), "5+".into()], cx),
            _ => {}
        }
    }
}

impl Render for MediaMenu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();
        let has_player = self.state.player.is_some();

        let target_h = if has_player { 224. } else { 132. };
        if (target_h - self.last_height).abs() > 0.5 {
            self.last_height = target_h;
            window.resize(size(px(WIDTH), px(target_h)));
        }

        let header_title = self
            .state
            .player
            .as_deref()
            .map(pretty_player)
            .unwrap_or_else(|| "Media".to_owned());

        let player_switcher = (self.state.players.len() > 1).then(|| {
            let current = self.state.player.as_deref().unwrap_or("");
            div().flex().items_center().gap(px(4.)).children(
                self.state
                    .players
                    .iter()
                    .take(3)
                    .enumerate()
                    .map(|(idx, p)| {
                        let active = p == current;
                        let target = p.clone();
                        div()
                            .id(("media-player-tab", idx))
                            .h(px(20.))
                            .px(px(7.))
                            .flex()
                            .items_center()
                            .border_1()
                            .border_color(rgb(if active {
                                palette.accent
                            } else {
                                palette.border
                            }))
                            .bg(rgb(if active { palette.accent } else { palette.bg }))
                            .text_size(px(10.))
                            .font_weight(if active {
                                FontWeight::SEMIBOLD
                            } else {
                                FontWeight::NORMAL
                            })
                            .text_color(rgb(if active { palette.ink } else { palette.muted }))
                            .cursor_pointer()
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(move |view, _, _, cx| {
                                    view.selected_player = Some(target.clone());
                                    view.refresh(cx);
                                }),
                            )
                            .child(pretty_player(p))
                    }),
            )
        });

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
                            .child("\u{e405}"),
                    )
                    .child(
                        div()
                            .text_color(rgb(palette.fg))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child(header_title),
                    )
                    .when_some(player_switcher, |el, tabs| el.child(tabs)),
            )
            .child(
                div()
                    .id("media-close")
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

        let body = if !has_player {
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
                        .child("\u{e019}"),
                )
                .child("Nothing playing right now")
        } else {
            let art = div()
                .size(px(74.))
                .flex_shrink_0()
                .border_1()
                .border_color(rgb(palette.border))
                .bg(rgb(palette.border))
                .overflow_hidden()
                .flex()
                .items_center()
                .justify_center()
                .child(match &self.art_image {
                    Some(image) => img(image.clone())
                        .size_full()
                        .object_fit(ObjectFit::Cover)
                        .into_any_element(),
                    None => div()
                        .font_family("Material Symbols Rounded")
                        .text_size(px(30.))
                        .text_color(rgb(palette.muted))
                        .child("\u{e019}")
                        .into_any_element(),
                });

            let title = if self.state.title.is_empty() {
                "Unknown track".to_owned()
            } else {
                self.state.title.clone()
            };
            let artist = if self.state.artist.is_empty() {
                "Unknown artist".to_owned()
            } else {
                self.state.artist.clone()
            };
            let album = (!self.state.album.is_empty()).then(|| self.state.album.clone());

            let ratio = if self.state.length_us > 0 {
                (self.state.position_us as f32 / self.state.length_us as f32).clamp(0., 1.)
            } else {
                0.
            };
            let pos_str = fmt_time(self.state.position_us);
            let len_str = if self.state.length_us > 0 {
                fmt_time(self.state.length_us)
            } else {
                "--:--".to_owned()
            };
            let length_us = self.state.length_us;
            let click_bounds = self.seek_bounds.clone();
            let track_bounds = self.seek_bounds.clone();

            let progress = div()
                .w_full()
                .flex()
                .flex_col()
                .gap(px(4.))
                .child(
                    div()
                        .id("media-seek")
                        .relative()
                        .w_full()
                        .h(px(14.))
                        .flex()
                        .items_center()
                        .cursor_pointer()
                        .on_scroll(cx.listener(|view, event: &ScrollEvent, _, cx| {
                            let y = event.delta.pixel_delta(px(30.)).y;
                            if y > px(0.) {
                                view.run_player_cmd(vec!["position".into(), "5+".into()], cx);
                            } else if y < px(0.) {
                                view.run_player_cmd(vec!["position".into(), "5-".into()], cx);
                            }
                        }))
                        .on_mouse_down(
                            MouseButton::Left,
                            cx.listener(move |view, event: &gpui::MouseDownEvent, _, cx| {
                                if length_us == 0 {
                                    return;
                                }
                                if let Some(bounds) = *click_bounds.borrow() {
                                    let width = f32::from(bounds.size.width).max(1.);
                                    let rel = (f32::from(event.position.x - bounds.left()) / width)
                                        .clamp(0., 1.);
                                    let target_sec =
                                        ((length_us as f64 / 1_000_000.) * f64::from(rel)).round()
                                            as u64;
                                    view.run_player_cmd(
                                        vec!["position".into(), target_sec.to_string()],
                                        cx,
                                    );
                                }
                            }),
                        )
                        .child(
                            div()
                                .w_full()
                                .h(px(6.))
                                .bg(rgb(palette.border))
                                .child(div().h_full().w(relative(ratio)).bg(rgb(palette.accent))),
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
                        .flex()
                        .justify_between()
                        .text_size(px(11.))
                        .text_color(rgb(palette.muted))
                        .child(pos_str)
                        .child(len_str),
                );

            let shuffle_on = self.state.shuffle == Some(true);
            let next_loop_arg = match self.state.loop_mode {
                Some(LoopMode::None) | None => "Playlist",
                Some(LoopMode::Playlist) => "Track",
                Some(LoopMode::Track) => "None",
            };
            let loop_active = matches!(
                self.state.loop_mode,
                Some(LoopMode::Track) | Some(LoopMode::Playlist)
            );
            let loop_icon = if self.state.loop_mode == Some(LoopMode::Track) {
                "\u{e041}"
            } else {
                "\u{e040}"
            };

            let controls = div()
                .w_full()
                .flex()
                .items_center()
                .justify_center()
                .gap(px(10.))
                .when(self.state.shuffle.is_some(), |el| {
                    let target = if shuffle_on { "Off" } else { "On" };
                    el.child(
                        div()
                            .id("media-shuffle")
                            .size(px(28.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .cursor_pointer()
                            .font_family("Material Symbols Rounded")
                            .text_size(px(17.))
                            .text_color(rgb(if shuffle_on {
                                palette.accent
                            } else {
                                palette.muted
                            }))
                            .when(pointer_in, |el| {
                                el.hover(|s| s.bg(rgb(palette.border)).text_color(rgb(palette.fg)))
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(move |view, _, _, cx| {
                                    view.run_player_cmd(vec!["shuffle".into(), target.into()], cx);
                                }),
                            )
                            .child("\u{e043}"),
                    )
                })
                .child(
                    div()
                        .id("media-prev")
                        .size(px(32.))
                        .flex()
                        .items_center()
                        .justify_center()
                        .border_1()
                        .border_color(rgb(palette.border))
                        .cursor_pointer()
                        .font_family("Material Symbols Rounded")
                        .text_size(px(20.))
                        .text_color(rgb(palette.fg))
                        .when(pointer_in, |el| el.hover(|s| s.bg(rgb(palette.border))))
                        .on_mouse_down(
                            MouseButton::Left,
                            cx.listener(|view, _, _, cx| {
                                view.run_player_cmd(vec!["previous".into()], cx);
                            }),
                        )
                        .child("\u{e045}"),
                )
                .child(
                    div()
                        .id("media-play-pause")
                        .size(px(36.))
                        .flex()
                        .items_center()
                        .justify_center()
                        .bg(rgb(palette.accent))
                        .text_color(rgb(palette.ink))
                        .cursor_pointer()
                        .font_family("Material Symbols Rounded")
                        .text_size(px(22.))
                        .on_mouse_down(
                            MouseButton::Left,
                            cx.listener(|view, _, _, cx| {
                                view.run_player_cmd(vec!["play-pause".into()], cx);
                            }),
                        )
                        .child(if self.state.playing {
                            "\u{e034}"
                        } else {
                            "\u{e037}"
                        }),
                )
                .child(
                    div()
                        .id("media-next")
                        .size(px(32.))
                        .flex()
                        .items_center()
                        .justify_center()
                        .border_1()
                        .border_color(rgb(palette.border))
                        .cursor_pointer()
                        .font_family("Material Symbols Rounded")
                        .text_size(px(20.))
                        .text_color(rgb(palette.fg))
                        .when(pointer_in, |el| el.hover(|s| s.bg(rgb(palette.border))))
                        .on_mouse_down(
                            MouseButton::Left,
                            cx.listener(|view, _, _, cx| {
                                view.run_player_cmd(vec!["next".into()], cx);
                            }),
                        )
                        .child("\u{e044}"),
                )
                .when(self.state.loop_mode.is_some(), |el| {
                    el.child(
                        div()
                            .id("media-loop")
                            .size(px(28.))
                            .flex()
                            .items_center()
                            .justify_center()
                            .cursor_pointer()
                            .font_family("Material Symbols Rounded")
                            .text_size(px(17.))
                            .text_color(rgb(if loop_active {
                                palette.accent
                            } else {
                                palette.muted
                            }))
                            .when(pointer_in, |el| {
                                el.hover(|s| s.bg(rgb(palette.border)).text_color(rgb(palette.fg)))
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(move |view, _, _, cx| {
                                    view.run_player_cmd(
                                        vec!["loop".into(), next_loop_arg.into()],
                                        cx,
                                    );
                                }),
                            )
                            .child(loop_icon),
                    )
                });

            div()
                .flex_1()
                .flex()
                .flex_col()
                .gap(px(10.))
                .child(
                    div().flex().items_center().gap(px(12.)).child(art).child(
                        div()
                            .flex_1()
                            .min_w_0()
                            .flex()
                            .flex_col()
                            .gap(px(2.))
                            .child(
                                div()
                                    .text_size(px(14.))
                                    .font_weight(FontWeight::SEMIBOLD)
                                    .text_color(rgb(palette.fg))
                                    .truncate()
                                    .child(title),
                            )
                            .child(
                                div()
                                    .text_size(px(12.))
                                    .text_color(rgb(palette.accent))
                                    .truncate()
                                    .child(artist),
                            )
                            .when_some(album, |el, alb| {
                                el.child(
                                    div()
                                        .text_size(px(11.))
                                        .text_color(rgb(palette.muted))
                                        .truncate()
                                        .child(alb),
                                )
                            }),
                    ),
                )
                .child(progress)
                .child(controls)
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
            .child(div().flex_1().p(px(14.)).flex().flex_col().child(body))
    }
}

fn pretty_player(name: &str) -> String {
    let base = name.split('.').next().unwrap_or(name);
    let mut chars = base.chars();
    match chars.next() {
        Some(first) => format!("{}{}", first.to_uppercase(), chars.as_str()),
        None => "Media".to_owned(),
    }
}

fn fmt_time(micros: u64) -> String {
    let total_secs = micros / 1_000_000;
    let mins = total_secs / 60;
    let secs = total_secs % 60;
    format!("{mins}:{secs:02}")
}

fn query_media(preferred: Option<&str>) -> MediaState {
    let players: Vec<String> = command_output("playerctl", &["-l"])
        .unwrap_or_default()
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .map(str::to_owned)
        .collect();
    if players.is_empty() {
        return MediaState::default();
    }
    let player = preferred
        .and_then(|p| players.iter().find(|cand| cand.as_str() == p).cloned())
        .or_else(|| players.first().cloned());
    let Some(player_name) = player.clone() else {
        return MediaState::default();
    };
    let fmt = "{{status}}\t{{title}}\t{{artist}}\t{{album}}\t{{mpris:artUrl}}\t{{position}}\t{{mpris:length}}";
    let Some(raw) = command_output(
        "playerctl",
        &["-p", &player_name, "metadata", "--format", fmt],
    ) else {
        return MediaState {
            players,
            player,
            ..MediaState::default()
        };
    };
    let mut parts = raw.splitn(7, '\t');
    let status = parts.next().unwrap_or("").trim();
    let title = parts.next().unwrap_or("").trim().to_owned();
    let artist = parts.next().unwrap_or("").trim().to_owned();
    let album = parts.next().unwrap_or("").trim().to_owned();
    let art_url = parts.next().unwrap_or("").trim().to_owned();
    let position_us = parts
        .next()
        .and_then(|v| v.trim().parse::<u64>().ok())
        .unwrap_or(0);
    let length_us = parts
        .next()
        .and_then(|v| v.trim().parse::<u64>().ok())
        .unwrap_or(0);

    let shuffle =
        command_output("playerctl", &["-p", &player_name, "shuffle"]).and_then(|s| {
            match s.trim() {
                "On" => Some(true),
                "Off" => Some(false),
                _ => None,
            }
        });
    let loop_mode =
        command_output("playerctl", &["-p", &player_name, "loop"]).and_then(|s| match s.trim() {
            "None" => Some(LoopMode::None),
            "Track" => Some(LoopMode::Track),
            "Playlist" => Some(LoopMode::Playlist),
            _ => None,
        });

    MediaState {
        players,
        player,
        playing: status == "Playing",
        title,
        artist,
        album,
        art_url,
        position_us,
        length_us,
        shuffle,
        loop_mode,
    }
}

fn fetch_art(art_url: &str) -> Option<Arc<RenderImage>> {
    let bytes = if let Some(path) = art_url.strip_prefix("file://") {
        let decoded = url::Url::parse(art_url)
            .ok()
            .and_then(|u| u.to_file_path().ok())
            .unwrap_or_else(|| PathBuf::from(path));
        fs::read(decoded).ok()?
    } else if art_url.starts_with("http://") || art_url.starts_with("https://") {
        let output = Command::new("curl")
            .args(["-fsSL", "--max-time", "3", art_url])
            .output()
            .ok()?;
        if !output.status.success() {
            return None;
        }
        output.stdout
    } else {
        return None;
    };
    decode_render_image(&bytes, 160, 160).ok()
}
