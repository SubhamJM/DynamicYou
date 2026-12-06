use std::{
    cell::RefCell,
    collections::HashSet,
    env, fs,
    io::{self, BufRead, Seek, Write},
    ops::Range,
    os::unix::{fs::PermissionsExt, process::CommandExt},
    path::{Component, Path, PathBuf},
    process::Stdio,
    rc::Rc,
    sync::Arc,
    time::Duration,
};

use anyhow::{Result, bail};
use gio::prelude::*;
use gpui::{
    App, Bounds, ClipboardItem, Context, Div, ElementInputHandler, EntityInputHandler, FocusHandle,
    FontWeight, KeyDownEvent, MouseButton, ObjectFit, Pixels, Point, ScrollEvent, ShapedLine,
    TextRun, UTF16Selection, Window, canvas, div, img, point, prelude::*, px, relative, rgb, size,
};
use unicode_segmentation::UnicodeSegmentation;

use crate::app_icons::ThemeChain;
use crate::{
    GRAPHICS_OVERRIDES, Palette,
    app_icons::{self, AppIcon},
    child_command, command_output, intel_vulkan_only, launch,
    preview::{Content as PreviewContent, Source as PreviewSource},
    sway, window_options,
};

const VISIBLE_ROWS: usize = 10;

#[derive(Clone, Copy, PartialEq, Eq)]
enum Mode {
    List,
    Clipboard,
    Apps,
    Run,
}

struct Item {
    label: String,
    search: String,
    app: Option<gio::AppInfo>,
    icon: Option<AppIcon>,
}

impl Item {
    fn new(label: String, app: Option<gio::AppInfo>) -> Self {
        let search = label.to_lowercase();
        let icon = app.as_ref().and_then(AppIcon::from_app);
        Self {
            label,
            search,
            app,
            icon,
        }
    }
}

pub struct MenuRequest {
    prompt: String,
    mode: Mode,
    items: Vec<Item>,
    wallpaper_library: Option<PathBuf>,
    initial_selection: usize,
}

impl MenuRequest {
    pub fn parse(arguments: &[String], config_directory: &Path) -> Result<Self> {
        let (prompt, mode, mut items, wallpaper_library) = match arguments {
            [flag] if flag == "--apps" => ("Apps".into(), Mode::Apps, desktop_apps(), None),
            [flag] if flag == "--run" => ("Run".into(), Mode::Run, path_commands(), None),
            [flag] if flag == "--clipboard" => {
                ("Clipboard".into(), Mode::Clipboard, read_items()?, None)
            }
            [flag, directory] if flag == "--wallpapers" => (
                "Wallpaper".into(),
                Mode::List,
                read_items()?,
                Some(PathBuf::from(directory)),
            ),
            [flag, prompt] if flag == "-p" || flag == "--prompt" => {
                (prompt.to_string(), Mode::List, read_items()?, None)
            }
            _ => bail!(
                "usage: zenith-shell bar | --apps | --run | --clipboard | --wallpapers DIRECTORY | -p PROMPT"
            ),
        };
        if mode == Mode::Clipboard {
            items.retain_mut(|item| {
                let Some((id, label)) = item.label.split_once('\t') else {
                    return false;
                };
                if id.parse::<u64>().is_err() {
                    return false;
                }
                item.search = label.to_lowercase();
                true
            });
        }
        let initial_selection = wallpaper_library
            .as_deref()
            .and_then(|library| {
                let saved = fs::read_to_string(config_directory.join("wallpaper.path")).ok()?;
                let saved = Path::new(saved.trim_end_matches(['\r', '\n']));
                let relative = saved.strip_prefix(library).ok()?;
                items
                    .iter()
                    .position(|item| Path::new(&item.label) == relative)
            })
            .unwrap_or(0);
        Ok(Self {
            prompt,
            mode,
            items,
            wallpaper_library,
            initial_selection,
        })
    }

    fn has_preview(&self) -> bool {
        self.wallpaper_library.is_some() || self.mode == Mode::Clipboard
    }

    fn item_label<'a>(&self, item: &'a Item) -> &'a str {
        if self.mode == Mode::Clipboard {
            item.label
                .split_once('\t')
                .map_or(item.label.as_str(), |(_, label)| label)
        } else {
            &item.label
        }
    }
}

fn read_items() -> io::Result<Vec<Item>> {
    io::stdin()
        .lock()
        .lines()
        .filter_map(|line| match line {
            Ok(line) if line.is_empty() => None,
            Ok(line) => Some(Ok(Item::new(line, None))),
            Err(error) => Some(Err(error)),
        })
        .collect()
}

fn desktop_apps() -> Vec<Item> {
    let mut seen = HashSet::new();
    let mut items = Vec::new();
    for app in gio::AppInfo::all()
        .into_iter()
        .filter(|app| app.should_show())
    {
        let mut label = app
            .display_name()
            .split_whitespace()
            .collect::<Vec<_>>()
            .join(" ");
        if label.is_empty() {
            continue;
        }
        if !seen.insert(label.clone()) {
            let id = app.id().map(|id| id.to_string()).unwrap_or_else(|| {
                app.executable()
                    .map(|path| path.display().to_string())
                    .unwrap_or_default()
            });
            label = format!("{label} ({id})");
        }
        items.push(Item::new(label, Some(app)));
    }
    items.sort_by(|left, right| left.search.cmp(&right.search));
    items
}

fn path_commands() -> Vec<Item> {
    let mut seen = HashSet::new();
    let mut items = Vec::new();
    for path in env::split_paths(&env::var_os("PATH").unwrap_or_default()) {
        let Ok(entries) = fs::read_dir(path) else {
            continue;
        };
        for entry in entries.flatten() {
            let Ok(name) = entry.file_name().into_string() else {
                continue;
            };
            if name.starts_with('.') || seen.contains(&name) {
                continue;
            }
            if entry
                .path()
                .metadata()
                .is_ok_and(|meta| meta.is_file() && meta.permissions().mode() & 0o111 != 0)
            {
                seen.insert(name.clone());
                items.push(Item::new(name, None));
            }
        }
    }
    items.sort_by(|left, right| left.search.cmp(&right.search));
    items
}

enum Selection {
    Text(String),
    App(gio::AppInfo),
    Search(String),
    Copy(String),
    Run(String),
}

struct QueryLayout {
    bounds: Bounds<Pixels>,
    line: ShapedLine,
}

#[derive(Default)]
struct Preview {
    shown: Option<(usize, Option<PreviewContent>)>,
    loading: bool,
}

struct Menu {
    request: MenuRequest,
    palette: Palette,
    result: Rc<RefCell<Option<Selection>>>,
    focus: FocusHandle,
    query: String,
    cursor: usize,
    anchor: usize,
    composing: Option<Range<usize>>,
    query_layout: Rc<RefCell<Option<QueryLayout>>>,
    filtered: Vec<usize>,
    selected: usize,
    offset: usize,
    rows: usize,
    calculation: Option<Result<String, String>>,
    preview: Preview,
    icon_theme: Option<Arc<ThemeChain>>,
}

impl Menu {
    fn new(
        request: MenuRequest,
        palette: Palette,
        result: Rc<RefCell<Option<Selection>>>,
        rows: usize,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) -> Self {
        let focus = cx.focus_handle();
        focus.focus(window, cx);
        let filtered = (0..request.items.len()).collect();
        let icon_theme = (request.mode == Mode::Apps).then(ThemeChain::load);
        let selected = request.initial_selection;
        let offset = selected
            .saturating_sub(rows / 2)
            .min(request.items.len().saturating_sub(rows));
        Self {
            request,
            palette,
            result,
            focus,
            query: String::new(),
            cursor: 0,
            anchor: 0,
            composing: None,
            query_layout: Rc::new(RefCell::new(None)),
            filtered,
            selected,
            offset,
            rows,
            calculation: None,
            preview: Preview::default(),
            icon_theme,
        }
    }

    fn update_matches(&mut self) {
        let query = self.query.to_lowercase();
        let terms: Vec<_> = query.split_whitespace().collect();
        self.filtered = self
            .request
            .items
            .iter()
            .enumerate()
            .filter_map(|(index, item)| {
                terms
                    .iter()
                    .all(|term| item.search.contains(term))
                    .then_some(index)
            })
            .collect();
        self.selected = 0;
        self.offset = 0;
    }

    fn selected_preview(&self) -> Option<(usize, PreviewSource)> {
        let index = *self.filtered.get(self.selected)?;
        let label = &self.request.items[index].label;
        if self.request.mode == Mode::Clipboard {
            let (id, _) = label.split_once('\t')?;
            return Some((index, PreviewSource::Clipboard(id.parse().ok()?)));
        }
        let directory = self.request.wallpaper_library.as_ref()?;
        let name = Path::new(label);
        if name
            .components()
            .all(|part| matches!(part, Component::Normal(_)))
        {
            Some((index, PreviewSource::Wallpaper(directory.join(name))))
        } else {
            None
        }
    }

    fn load_preview(&mut self, cx: &mut Context<Self>) {
        let Some((index, _)) = self.selected_preview() else {
            self.preview.shown = None;
            return;
        };
        if self.preview.loading
            || self
                .preview
                .shown
                .as_ref()
                .is_some_and(|(shown, _)| *shown == index)
        {
            return;
        }
        self.preview.loading = true;
        let changing_preview = self.preview.shown.is_some();
        cx.spawn(async move |view, cx| {
            let executor = cx.background_executor().clone();
            if changing_preview {
                executor.timer(Duration::from_millis(85)).await;
            }
            let selected = view
                .update(cx, |menu, _| menu.selected_preview())
                .ok()
                .flatten();
            let preview = if let Some((index, source)) = selected {
                let content = executor.spawn(async move { source.load().ok() }).await;
                Some((index, content))
            } else {
                None
            };
            let _ = view.update(cx, |menu, cx| {
                menu.preview.loading = false;
                if let Some((index, image)) = preview
                    && menu.filtered.get(menu.selected) == Some(&index)
                {
                    menu.preview.shown = Some((index, image));
                }
                cx.notify();
            });
        })
        .detach();
    }

    fn preview_panel(&self, cx: &mut Context<Self>) -> Div {
        let palette = self.palette;
        let selected = self.selected_preview();
        let preview = selected.as_ref().and_then(|(index, _)| {
            self.preview
                .shown
                .as_ref()
                .filter(|(shown, _)| shown == index)
        });
        let clipboard = self.request.mode == Mode::Clipboard;
        let content = match preview {
            Some((_, Some(PreviewContent::Image(image)))) => img(image.clone())
                .size_full()
                .object_fit(ObjectFit::Contain)
                .into_any_element(),
            Some((index, Some(PreviewContent::Text(text)))) => div()
                .id(("clipboard-text", *index))
                .size_full()
                .overflow_y_scroll()
                .p(px(12.))
                .font_family("monospace")
                .text_size(px(13.))
                .line_height(px(19.))
                .child(text.clone())
                .into_any_element(),
            _ => div()
                .text_color(rgb(palette.muted))
                .child(match (preview, &selected) {
                    (Some(_), _) => "Preview unavailable",
                    (None, Some(_)) => "Loading preview…",
                    _ if clipboard => "No clipboard entry selected",
                    _ => "No wallpaper selected",
                })
                .into_any_element(),
        };

        div()
            .flex_1()
            .min_w_0()
            .flex()
            .flex_col()
            .gap(px(10.))
            .p(px(14.))
            .border_l_1()
            .border_color(rgb(palette.border))
            .child(
                div()
                    .flex_1()
                    .min_h_0()
                    .flex()
                    .items_center()
                    .justify_center()
                    .overflow_hidden()
                    .rounded(px(6.))
                    .bg(rgb(palette.bg).blend(rgb(palette.border).opacity(0.35)))
                    .child(content),
            )
            .when_some(selected, |el, (index, _)| {
                el.child(
                    div()
                        .flex()
                        .items_center()
                        .gap(px(12.))
                        .child(
                            div()
                                .min_w_0()
                                .flex_1()
                                .truncate()
                                .text_color(rgb(palette.muted))
                                .when(!clipboard, |el| {
                                    el.child(self.request.items[index].label.clone())
                                }),
                        )
                        .child(
                            div()
                                .id("apply-preview-selection")
                                .h(px(32.))
                                .flex_shrink_0()
                                .flex()
                                .items_center()
                                .px(px(12.))
                                .rounded(px(5.))
                                .cursor_pointer()
                                .bg(rgb(palette.accent))
                                .text_color(rgb(palette.ink))
                                .hover(|style| {
                                    style
                                        .bg(rgb(palette.accent)
                                            .blend(rgb(palette.fg).opacity(0.15)))
                                })
                                .on_click(cx.listener(|menu, _, _, cx| menu.accept(false, cx)))
                                .child(if clipboard { "Copy" } else { "Set wallpaper" }),
                        ),
                )
            })
    }

    fn move_selection(&mut self, delta: isize, wrap: bool) {
        let count = self.filtered.len() as isize;
        if count == 0 {
            return;
        }
        let position = self.selected as isize + delta;
        self.selected = if wrap {
            position.rem_euclid(count)
        } else {
            position.clamp(0, count - 1)
        } as usize;
        self.offset = self.offset.clamp(
            self.selected.saturating_add(1).saturating_sub(self.rows),
            self.selected,
        );
    }

    fn set_cursor(&mut self, new: usize, extend: bool) {
        self.cursor = new;
        if !extend {
            self.anchor = new;
        }
    }

    fn replace_selection(&mut self, text: &str) {
        self.replace_range(self.selection(), text);
    }

    fn selection(&self) -> Range<usize> {
        self.anchor.min(self.cursor)..self.anchor.max(self.cursor)
    }

    fn replace_range(&mut self, range: Range<usize>, text: &str) {
        let start = range.start;
        self.query.replace_range(range, text);
        self.composing = None;
        self.set_cursor(start + text.len(), false);
        self.update_matches();
    }

    fn utf16(&self, index: usize) -> usize {
        self.query[..index].encode_utf16().count()
    }

    fn byte_range(&self, range: Range<usize>) -> Range<usize> {
        utf16_to_byte(&self.query, range.start)..utf16_to_byte(&self.query, range.end)
    }

    fn edit_range(&self, range: Option<Range<usize>>) -> Range<usize> {
        range
            .map(|range| self.byte_range(range))
            .or_else(|| self.composing.clone())
            .unwrap_or_else(|| self.selection())
    }

    fn prev(&self) -> usize {
        self.query[..self.cursor]
            .grapheme_indices(true)
            .next_back()
            .map_or(0, |(index, _)| index)
    }

    fn next(&self) -> usize {
        self.query[self.cursor..]
            .graphemes(true)
            .next()
            .map_or(self.cursor, |grapheme| self.cursor + grapheme.len())
    }

    fn finish(&self, selection: Selection, cx: &mut Context<Self>) {
        self.result.replace(Some(selection));
        cx.quit();
    }

    fn accept(&mut self, raw: bool, cx: &mut Context<Self>) {
        if let Some(calculation) = &self.calculation {
            if let Ok(value) = calculation {
                self.finish(Selection::Copy(value.clone()), cx);
            } else {
                cx.quit();
            }
            return;
        }

        let preview = self.request.has_preview();
        if preview && self.selected_preview().is_none() {
            return;
        }
        let item = (!raw || preview)
            .then(|| self.filtered.get(self.selected))
            .flatten()
            .map(|index| &self.request.items[*index]);
        let text = item.map_or(self.query.as_str(), |item| &item.label);
        if text.is_empty() {
            return;
        }
        match self.request.mode {
            Mode::List | Mode::Clipboard => self.finish(Selection::Text(text.to_owned()), cx),
            Mode::Run => self.finish(Selection::Run(text.to_owned()), cx),
            Mode::Apps => {
                if let Some(app) = item.and_then(|item| item.app.clone()) {
                    self.finish(Selection::App(app), cx);
                } else if let Some(query) = text
                    .strip_prefix('?')
                    .map(str::trim)
                    .filter(|query| !query.is_empty())
                {
                    self.finish(Selection::Search(query.to_owned()), cx);
                } else if let Some(expression) = text
                    .strip_prefix('=')
                    .map(str::trim)
                    .filter(|expr| !expr.is_empty())
                {
                    let expression = expression.to_owned();
                    self.calculation = Some(Err("Calculating…".into()));
                    cx.spawn(async move |this, cx| {
                        let result = cx
                            .background_executor()
                            .spawn(async move {
                                command_output("qalc", &["-t", "-m", "2000", "--", &expression])
                                    .map(|text| {
                                        text.split_whitespace().collect::<Vec<_>>().join(" ")
                                    })
                                    .filter(|text| !text.is_empty())
                                    .ok_or_else(|| "Could not evaluate expression".to_owned())
                            })
                            .await;
                        let _ = this.update(cx, |view, cx| {
                            view.calculation = Some(result);
                            cx.notify();
                        });
                    })
                    .detach();
                    cx.notify();
                }
            }
        }
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        let key = &event.keystroke;
        let ctrl = key.modifiers.control;
        let shift = key.modifiers.shift;
        match (ctrl, key.key.as_str()) {
            (_, "escape") | (true, "g" | "[") => cx.quit(),
            (_, "enter" | "return" | "kp_enter") => self.accept(shift, cx),
            _ if self.calculation.is_some() => return,
            (_, "down") | (true, "n") => self.move_selection(1, true),
            (_, "up") | (true, "p") => self.move_selection(-1, true),
            (_, "pagedown" | "page_down") => self.move_selection(self.rows as isize, false),
            (_, "pageup" | "page_up") => self.move_selection(-(self.rows as isize), false),
            (_, "left") => self.set_cursor(
                if !shift && self.cursor != self.anchor {
                    self.cursor.min(self.anchor)
                } else {
                    self.prev()
                },
                shift,
            ),
            (_, "right") => self.set_cursor(
                if !shift && self.cursor != self.anchor {
                    self.cursor.max(self.anchor)
                } else {
                    self.next()
                },
                shift,
            ),
            (_, "home") => self.set_cursor(0, shift),
            (_, "end") => self.set_cursor(self.query.len(), shift),
            (_, "backspace" | "delete") => {
                if self.cursor == self.anchor {
                    self.anchor = if key.key == "backspace" {
                        self.prev()
                    } else {
                        self.next()
                    };
                }
                self.replace_selection("");
            }
            (_, "tab") => {
                if let Some(index) = self.filtered.get(self.selected) {
                    self.query = self
                        .request
                        .item_label(&self.request.items[*index])
                        .to_owned();
                    self.set_cursor(self.query.len(), false);
                    self.update_matches();
                }
            }
            (true, "a") => {
                self.anchor = 0;
                self.cursor = self.query.len();
            }
            (true, "c" | "x") => {
                if self.anchor == self.cursor {
                    if key.key == "c" {
                        cx.quit();
                    }
                } else {
                    let selected =
                        &self.query[self.anchor.min(self.cursor)..self.anchor.max(self.cursor)];
                    cx.write_to_clipboard(ClipboardItem::new_string(selected.to_owned()));
                    if key.key == "x" {
                        self.replace_selection("");
                    }
                }
            }
            (true, "v") => {
                if let Some(text) = cx.read_from_clipboard().and_then(|item| item.text()) {
                    self.replace_selection(&text.replace(['\r', '\n'], " "));
                }
            }
            _ => {
                let Some(text) = &key.key_char else { return };
                if text.chars().any(char::is_control) {
                    return;
                }
                self.replace_range(self.edit_range(None), text);
            }
        }
        cx.stop_propagation();
        window.notify_text_input_changed(&self.focus);
        cx.notify();
    }

    fn scroll(&mut self, event: &ScrollEvent, _: &mut Window, cx: &mut Context<Self>) {
        let delta = event.delta.pixel_delta(px(32.)).y;
        if delta != px(0.) {
            self.move_selection(if delta > px(0.) { -1 } else { 1 }, false);
            cx.notify();
        }
    }
}

fn utf16_to_byte(text: &str, offset: usize) -> usize {
    let mut units = 0;
    for (index, character) in text.char_indices() {
        if units + character.len_utf16() > offset {
            return index;
        }
        units += character.len_utf16();
    }
    text.len()
}

impl EntityInputHandler for Menu {
    fn text_for_range(
        &mut self,
        range: Range<usize>,
        adjusted: &mut Option<Range<usize>>,
        _: &mut Window,
        _: &mut Context<Self>,
    ) -> Option<String> {
        let range = self.byte_range(range);
        *adjusted = Some(self.utf16(range.start)..self.utf16(range.end));
        Some(self.query[range].to_owned())
    }

    fn selected_text_range(
        &mut self,
        _: bool,
        _: &mut Window,
        _: &mut Context<Self>,
    ) -> Option<UTF16Selection> {
        let range = self.selection();
        Some(UTF16Selection {
            range: self.utf16(range.start)..self.utf16(range.end),
            reversed: self.cursor < self.anchor,
        })
    }

    fn marked_text_range(&self, _: &mut Window, _: &mut Context<Self>) -> Option<Range<usize>> {
        self.composing
            .as_ref()
            .map(|range| self.utf16(range.start)..self.utf16(range.end))
    }

    fn unmark_text(&mut self, _: &mut Window, cx: &mut Context<Self>) {
        self.composing = None;
        cx.notify();
    }

    fn replace_text_in_range(
        &mut self,
        range: Option<Range<usize>>,
        text: &str,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) {
        let text = text.replace(['\n', '\r'], " ");
        self.replace_range(self.edit_range(range), &text);
        window.notify_text_input_changed(&self.focus);
        cx.notify();
    }

    fn replace_and_mark_text_in_range(
        &mut self,
        range: Option<Range<usize>>,
        text: &str,
        selection: Option<Range<usize>>,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) {
        let range = self.edit_range(range);
        let start = range.start;
        self.replace_range(range, text);
        self.composing = (!text.is_empty()).then_some(start..start + text.len());
        if let Some(selection) = selection {
            self.anchor = start + utf16_to_byte(text, selection.start);
            self.cursor = start + utf16_to_byte(text, selection.end);
        }
        window.notify_text_input_changed(&self.focus);
        cx.notify();
    }

    fn bounds_for_range(
        &mut self,
        range: Range<usize>,
        bounds: Bounds<Pixels>,
        _: &mut Window,
        _: &mut Context<Self>,
    ) -> Option<Bounds<Pixels>> {
        let layout = self.query_layout.borrow();
        let line = &layout.as_ref()?.line;
        let range = self.byte_range(range);
        let left = line.x_for_index(range.start);
        let right = line.x_for_index(range.end);
        Some(Bounds::new(
            point(bounds.left() + left.min(right), bounds.top()),
            size((right - left).abs().max(px(1.)), bounds.size.height),
        ))
    }

    fn character_index_for_point(
        &mut self,
        point: Point<Pixels>,
        _: &mut Window,
        _: &mut Context<Self>,
    ) -> Option<usize> {
        let layout = self.query_layout.borrow();
        let QueryLayout { bounds, line } = layout.as_ref()?;
        Some(self.utf16(line.closest_index_for_x(point.x - bounds.left())))
    }
}

impl Render for Menu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let has_preview = self.request.has_preview();
        if has_preview {
            self.load_preview(cx);
        }
        let title = if self.calculation.is_some() {
            "Calculator"
        } else {
            &self.request.prompt
        };
        let hint = match self.request.mode {
            Mode::Apps => "= calculate   ? search   Shift+Enter",
            Mode::Run => "Enter to run",
            Mode::Clipboard => "Filter clipboard history",
            Mode::List if has_preview => "Filter wallpapers",
            Mode::List => "Type to filter",
        };
        let start = self.anchor.min(self.cursor);
        let end = self.anchor.max(self.cursor);
        let selection = &self.query[start..end];
        let entity = cx.entity();
        let focus = self.focus.clone();
        let input_text = self.query.clone();
        let layout = self.query_layout.clone();
        let input = canvas(
            move |bounds, window, _| {
                let style = window.text_style();
                let run = TextRun {
                    len: input_text.len(),
                    font: style.font(),
                    color: style.color,
                    background_color: None,
                    underline: None,
                    strikethrough: None,
                };
                let line =
                    window
                        .text_system()
                        .shape_line(input_text.into(), px(14.), &[run], None);
                layout.replace(Some(QueryLayout { bounds, line }));
            },
            move |bounds, _, window, cx| {
                window.handle_input(&focus, ElementInputHandler::new(bounds, entity), cx);
            },
        )
        .absolute()
        .inset_0();
        let query = div()
            .relative()
            .flex()
            .items_center()
            .flex_1()
            .min_w_0()
            .overflow_hidden()
            .whitespace_nowrap()
            .child(input)
            .child(self.query[..start].to_owned())
            .when(selection.is_empty(), |el| {
                el.child(
                    div()
                        .w(px(1.))
                        .h(px(18.))
                        .flex_shrink_0()
                        .bg(rgb(palette.accent)),
                )
            })
            .when(!selection.is_empty(), |el| {
                el.child(
                    div()
                        .bg(rgb(palette.accent))
                        .text_color(rgb(palette.ink))
                        .child(selection.to_owned()),
                )
            })
            .child(self.query[end..].to_owned())
            .when(self.query.is_empty(), |el| {
                el.child(
                    div()
                        .ml_2()
                        .text_color(rgb(palette.muted))
                        .truncate()
                        .child(hint),
                )
            });
        let list = div()
            .flex()
            .flex_col()
            .gap(px(2.))
            .px(px(8.))
            .py(px(6.))
            .when(has_preview, |el| el.on_scroll(cx.listener(Self::scroll)));
        let list = if let Some(calculation) = &self.calculation {
            let (value, copyable) = match calculation {
                Ok(value) => (value, true),
                Err(value) => (value, false),
            };
            list.child(
                div()
                    .id("calculation")
                    .flex()
                    .min_h(px(32.))
                    .items_center()
                    .px(px(12.))
                    .text_color(rgb(if copyable { palette.ink } else { palette.muted }))
                    .when(copyable, |el| {
                        el.bg(rgb(palette.accent))
                            .cursor_pointer()
                            .on_click(cx.listener(|view, _, _, cx| view.accept(false, cx)))
                    })
                    .child(value.clone()),
            )
            .when(copyable, |el| {
                el.child(
                    div()
                        .px(px(12.))
                        .py(px(6.))
                        .text_color(rgb(palette.muted))
                        .child("Enter to copy"),
                )
            })
        } else if self.filtered.is_empty() {
            let message = if self.request.mode == Mode::Apps && self.query.starts_with(['=', '?']) {
                "Press Shift+Enter to submit"
            } else if self.request.mode == Mode::Run && !self.query.is_empty() {
                "Press Enter to run this command"
            } else if self.request.mode == Mode::Clipboard && self.request.items.is_empty() {
                "Clipboard history is empty"
            } else {
                "No matches"
            };
            list.child(
                div()
                    .px(px(12.))
                    .py(px(6.))
                    .text_color(rgb(palette.muted))
                    .child(message),
            )
        } else {
            list.children(
                self.filtered
                    .iter()
                    .enumerate()
                    .skip(self.offset)
                    .take(self.rows)
                    .map(|(position, index)| {
                        let selected = position == self.selected;
                        let item = &self.request.items[*index];
                        div()
                            .id(("entry", position))
                            .h(px(32.))
                            .flex()
                            .items_center()
                            .gap(px(9.))
                            .px(px(12.))
                            .cursor_pointer()
                            .when(selected, |el| {
                                el.bg(rgb(palette.accent)).text_color(rgb(palette.ink))
                            })
                            .when(!selected, |el| {
                                el.hover(|style| style.bg(rgb(palette.border)))
                            })
                            .on_mouse_down(
                                MouseButton::Left,
                                cx.listener(move |view, event: &gpui::MouseDownEvent, _, cx| {
                                    view.selected = position;
                                    if has_preview && event.click_count < 2 {
                                        cx.notify();
                                    } else {
                                        view.accept(false, cx);
                                    }
                                }),
                            )
                            .when(self.request.mode == Mode::Apps, |el| {
                                el.child(app_icons::render(
                                    item.icon.as_ref(),
                                    self.icon_theme.as_ref(),
                                    if selected { palette.ink } else { palette.muted },
                                    window,
                                    cx,
                                ))
                            })
                            .child(
                                div()
                                    .truncate()
                                    .child(self.request.item_label(item).to_owned()),
                            )
                    }),
            )
        };
        div()
            .size_full()
            .flex()
            .flex_col()
            .overflow_hidden()
            .bg(rgb(palette.bg))
            .font_family("Readex Pro")
            .text_size(px(14.))
            .text_color(rgb(palette.fg))
            .track_focus(&self.focus)
            .on_key_down(cx.listener(Self::on_key))
            .when(!has_preview, |el| el.on_scroll(cx.listener(Self::scroll)))
            .child(
                div()
                    .h(px(44.))
                    .flex_shrink_0()
                    .flex()
                    .items_center()
                    .gap(px(14.))
                    .px(px(20.))
                    .border_b_1()
                    .border_color(rgb(palette.border))
                    .child(
                        div()
                            .text_color(rgb(palette.accent))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child(title.to_owned()),
                    )
                    .when(self.calculation.is_none(), |el| el.child(query)),
            )
            .child(if has_preview {
                div()
                    .flex()
                    .flex_1()
                    .min_h_0()
                    .child(list.w(relative(0.36)).min_w_0())
                    .child(self.preview_panel(cx))
                    .into_any_element()
            } else {
                list.into_any_element()
            })
    }
}

fn app_launch_context() -> Option<gio::AppLaunchContext> {
    if !intel_vulkan_only() {
        return None;
    }
    let context = gio::AppLaunchContext::new();
    for setting in GRAPHICS_OVERRIDES {
        context.unsetenv(setting);
    }
    Some(context)
}

pub fn run(request: MenuRequest, palette: Palette, arguments: &[String]) -> Result<()> {
    let retry_input = (intel_vulkan_only() && matches!(request.mode, Mode::List | Mode::Clipboard))
        .then(|| {
            request
                .items
                .iter()
                .map(|item| item.label.as_str())
                .collect::<Vec<_>>()
                .join("\n")
        });
    let result = Rc::new(RefCell::new(None));
    let error = Rc::new(RefCell::new(None));
    let selection = result.clone();
    let startup_error = error.clone();
    let has_preview = request.has_preview();
    let rows = match request.mode {
        Mode::Clipboard => VISIBLE_ROWS + 2,
        _ if has_preview => VISIBLE_ROWS,
        _ => request.items.len().clamp(1, VISIBLE_ROWS),
    };
    gpui_platform::application().run(move |cx: &mut App| {
        cx.on_window_closed(|cx, _| {
            if cx.windows().is_empty() {
                cx.quit();
            }
        })
        .detach();
        let width = if has_preview {
            cx.primary_display().map_or(px(940.), |display| {
                (display.bounds().size.width - px(24.)).clamp(px(320.), px(940.))
            })
        } else {
            px(700.)
        };
        let options = window_options(cx, width, px(56. + 34. * rows as f32));
        let open = cx.open_window(options, move |window, cx| {
            cx.new(|cx| Menu::new(request, palette, selection, rows, window, cx))
        });
        cx.spawn(async move |cx| {
            if let Err(error) = open.await {
                startup_error.replace(Some(error));
                cx.update(|cx| cx.quit());
            }
        })
        .detach();
    });

    if let Some(error) = error.take() {
        if intel_vulkan_only() {
            eprintln!("Retrying the Zenith menu with default graphics drivers: {error:#}");
            let mut command = child_command(env::current_exe()?);
            command.args(arguments);
            if let Some(input) = retry_input {
                let mut file = tempfile::tempfile()?;
                file.write_all(input.as_bytes())?;
                file.rewind()?;
                command.stdin(Stdio::from(file));
            }
            return Err(command.exec().into());
        }
        return Err(error);
    }
    let Some(selection) = result.take() else {
        std::process::exit(1)
    };
    match selection {
        Selection::Text(text) => println!("{text}"),
        Selection::App(app) => app.launch(&[], app_launch_context().as_ref())?,
        Selection::Search(query) => {
            let mut url = url::Url::parse("https://www.google.com/search")?;
            url.query_pairs_mut().append_pair("q", &query);
            gio::AppInfo::launch_default_for_uri(url.as_str(), app_launch_context().as_ref())?;
        }
        Selection::Copy(text) => launch("wl-copy", &["--", &text]),
        Selection::Run(command) => sway::command(&format!("exec {command}"))?,
    }
    Ok(())
}
