use std::{collections::HashMap, process::Command, rc::Rc};

use gio::glib::{Variant, variant::ObjectPath};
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

type Interfaces = HashMap<String, HashMap<String, Variant>>;

#[derive(Clone)]
pub struct BluetoothDevice {
    pub address: String,
    pub name: String,
    pub icon_kind: String,
    pub connected: bool,
    pub paired: bool,
    pub battery: Option<u8>,
}

#[derive(Clone, Default)]
pub struct BluetoothState {
    pub powered: bool,
    pub has_adapter: bool,
    pub devices: Vec<BluetoothDevice>,
}

pub struct BluetoothMenu {
    pub palette: Palette,
    focus: FocusHandle,
    last_height: f32,
    state: BluetoothState,
    loading: bool,
    scanning: bool,
    busy_message: Option<String>,
    error_message: Option<String>,
    on_close: Rc<dyn Fn(&mut Window, &mut App)>,
}

impl BluetoothMenu {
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
            state: BluetoothState::default(),
            loading: true,
            scanning: false,
            busy_message: None,
            error_message: None,
            on_close,
        };
        menu.refresh(false, cx);
        menu
    }

    pub fn window_options(display_id: DisplayId) -> WindowOptions {
        WindowOptions {
            app_id: Some("zenith-bluetooth-menu".into()),
            titlebar: None,
            focus: true,
            display_id: Some(display_id),
            window_bounds: Some(WindowBounds::Windowed(Bounds {
                origin: point(px(0.), px(0.)),
                size: size(px(WIDTH), px(HEIGHT)),
            })),
            kind: WindowKind::LayerShell(LayerShellOptions {
                namespace: "zenith-bluetooth-menu".into(),
                anchor: Anchor::TOP | Anchor::RIGHT,
                layer: Layer::Overlay,
                exclusive_zone: None,
                exclusive_edge: None,
                margin: Some((px(6.), px(36.), px(0.), px(0.))),
                keyboard_interactivity: KeyboardInteractivity::OnDemand,
            }),
            ..Default::default()
        }
    }

    fn close(&self, window: &mut Window, cx: &mut App) {
        (self.on_close)(window, cx);
    }

    fn refresh(&mut self, scan: bool, cx: &mut Context<Self>) {
        self.loading = true;
        if scan {
            self.scanning = true;
            self.busy_message = Some("Scanning for devices…".into());
        }
        cx.notify();
        cx.spawn(async move |this, cx| {
            let state = cx
                .background_executor()
                .spawn(async move {
                    if scan {
                        let _ = run_bluetoothctl(&["--timeout", "4", "scan", "on"]);
                    }
                    query_bluetooth()
                })
                .await;
            let _ = this.update(cx, |view, cx| {
                view.state = state;
                view.loading = false;
                if scan {
                    view.scanning = false;
                    view.busy_message = None;
                }
                cx.notify();
            });
        })
        .detach();
    }

    fn run_bt_task(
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
                    (result, query_bluetooth())
                })
                .await;
            let _ = this.update(cx, |view, cx| {
                view.busy_message = None;
                match outcome.0 {
                    Ok(()) => view.error_message = None,
                    Err(err) => view.error_message = Some(err),
                }
                view.state = outcome.1;
                view.loading = false;
                cx.notify();
            });
        })
        .detach();
    }

    fn toggle_power(&mut self, cx: &mut Context<Self>) {
        let target = if self.state.powered { "off" } else { "on" };
        self.run_bt_task(
            if target == "on" {
                "Turning Bluetooth on…"
            } else {
                "Turning Bluetooth off…"
            },
            cx,
            move || run_bluetoothctl(&["power", target]),
        );
    }

    fn connect_device(&mut self, device: &BluetoothDevice, cx: &mut Context<Self>) {
        let addr = device.address.clone();
        let name = device.name.clone();
        let paired = device.paired;
        self.run_bt_task(
            if paired {
                format!("Connecting to {name}…")
            } else {
                format!("Pairing with {name}…")
            },
            cx,
            move || {
                if !paired {
                    run_bluetoothctl(&["pair", &addr])?;
                    let _ = run_bluetoothctl(&["trust", &addr]);
                }
                run_bluetoothctl(&["connect", &addr])
            },
        );
    }

    fn disconnect_device(&mut self, device: &BluetoothDevice, cx: &mut Context<Self>) {
        let addr = device.address.clone();
        let name = device.name.clone();
        self.run_bt_task(format!("Disconnecting {name}…"), cx, move || {
            run_bluetoothctl(&["disconnect", &addr])
        });
    }

    fn forget_device(&mut self, device: &BluetoothDevice, cx: &mut Context<Self>) {
        let addr = device.address.clone();
        let name = device.name.clone();
        self.run_bt_task(format!("Removing {name}…"), cx, move || {
            run_bluetoothctl(&["remove", &addr])
        });
    }

    fn on_key(&mut self, event: &KeyDownEvent, window: &mut Window, cx: &mut Context<Self>) {
        if event.keystroke.key.as_str() == "escape" {
            self.close(window, cx);
        }
    }
}

impl Render for BluetoothMenu {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let palette = self.palette;
        let pointer_in = window.is_window_hovered();
        let powered = self.state.powered;
        let has_adapter = self.state.has_adapter;

        let connected_devices: Vec<BluetoothDevice> = if powered {
            self.state
                .devices
                .iter()
                .filter(|d| d.connected)
                .cloned()
                .collect()
        } else {
            Vec::new()
        };
        let other_devices: Vec<BluetoothDevice> = if powered {
            self.state
                .devices
                .iter()
                .filter(|d| !d.connected)
                .take(6)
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

        let mut target_h = 42. + 24.;
        if status_banner.is_some() {
            target_h += 24.;
        }
        if !has_adapter || !powered || (connected_devices.is_empty() && other_devices.is_empty()) {
            target_h += 76.;
        } else {
            if !connected_devices.is_empty() {
                let n = connected_devices.len() as f32;
                target_h += n * 50. + (n - 1.).max(0.) * 6.;
                if !other_devices.is_empty() {
                    target_h += 17.;
                }
            }
            if !other_devices.is_empty() {
                let n = other_devices.len() as f32;
                target_h += n * 38. + (n - 1.).max(0.) * 2.;
            }
        }
        let target_h = target_h.clamp(142., 430.);
        if (target_h - self.last_height).abs() > 0.5 {
            self.last_height = target_h;
            window.resize(size(px(WIDTH), px(target_h)));
        }

        let count_hint = (powered && !self.state.devices.is_empty())
            .then(|| format!("{}", self.state.devices.len()));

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
                            .text_color(rgb(if powered {
                                palette.accent
                            } else {
                                palette.muted
                            }))
                            .child(if !powered {
                                "\u{e1a9}"
                            } else if !connected_devices.is_empty() {
                                "\u{e1a8}"
                            } else {
                                "\u{e1a7}"
                            }),
                    )
                    .child(
                        div()
                            .text_color(rgb(palette.fg))
                            .font_weight(FontWeight::SEMIBOLD)
                            .child("Bluetooth"),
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
                    .when(powered, |el| {
                        el.child(
                            div()
                                .id("bt-scan")
                                .size(px(24.))
                                .flex()
                                .items_center()
                                .justify_center()
                                .cursor_pointer()
                                .font_family("Material Symbols Rounded")
                                .text_size(px(16.))
                                .text_color(rgb(if self.scanning {
                                    palette.accent
                                } else {
                                    palette.muted
                                }))
                                .when(pointer_in, |el| {
                                    el.hover(|s| {
                                        s.bg(rgb(palette.border)).text_color(rgb(palette.fg))
                                    })
                                })
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| {
                                        if !view.scanning {
                                            view.refresh(true, cx);
                                        }
                                    }),
                                )
                                .child("\u{e5d5}"),
                        )
                    })
                    .when(has_adapter, |el| {
                        el.child(
                            div()
                                .id("bt-power-toggle")
                                .h(px(24.))
                                .px(px(10.))
                                .flex()
                                .items_center()
                                .border_1()
                                .border_color(rgb(if powered {
                                    palette.accent
                                } else {
                                    palette.border
                                }))
                                .bg(rgb(if powered { palette.accent } else { palette.bg }))
                                .text_color(rgb(if powered { palette.ink } else { palette.muted }))
                                .text_size(px(11.))
                                .font_weight(FontWeight::SEMIBOLD)
                                .cursor_pointer()
                                .when(pointer_in && !powered, |el| {
                                    el.hover(|s| {
                                        s.bg(rgb(palette.border)).text_color(rgb(palette.fg))
                                    })
                                })
                                .on_mouse_down(
                                    MouseButton::Left,
                                    cx.listener(|view, _, _, cx| view.toggle_power(cx)),
                                )
                                .child(if powered { "On" } else { "Off" }),
                        )
                    })
                    .child(
                        div()
                            .id("bt-close")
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

        let body = if !has_adapter {
            div()
                .flex_1()
                .flex()
                .items_center()
                .justify_center()
                .text_color(rgb(palette.muted))
                .child("No Bluetooth adapter found")
        } else if !powered {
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
                        .child("\u{e1a9}"),
                )
                .child("Bluetooth is turned off")
        } else if self.loading && self.state.devices.is_empty() {
            div()
                .flex_1()
                .flex()
                .items_center()
                .justify_center()
                .text_color(rgb(palette.muted))
                .child("Loading Bluetooth devices…")
        } else if connected_devices.is_empty() && other_devices.is_empty() {
            div()
                .flex_1()
                .flex()
                .items_center()
                .justify_center()
                .text_color(rgb(palette.muted))
                .child("No Bluetooth devices found")
        } else {
            let has_both = !connected_devices.is_empty() && !other_devices.is_empty();
            div()
                .flex_1()
                .flex()
                .flex_col()
                .gap(px(2.))
                .children(connected_devices.into_iter().enumerate().map(|(idx, dev)| {
                    let dev_disconnect = dev.clone();
                    let sub = match dev.battery {
                        Some(pct) => format!("Connected · {pct}%"),
                        None => "Connected".to_owned(),
                    };
                    div()
                        .id(("bt-active", idx))
                        .w_full()
                        .h(px(50.))
                        .when(idx > 0, |el| el.mt(px(4.)))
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
                                                .child(device_icon(&dev.icon_kind)),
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
                                                        .child(dev.name.clone()),
                                                )
                                                .child(
                                                    div()
                                                        .text_size(px(11.))
                                                        .text_color(rgb(palette.accent))
                                                        .child(sub),
                                                ),
                                        ),
                                )
                                .child(
                                    div()
                                        .id(("bt-disconnect", idx))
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
                                                s.bg(rgb(palette.accent))
                                                    .text_color(rgb(palette.ink))
                                            })
                                        })
                                        .on_mouse_down(
                                            MouseButton::Left,
                                            cx.listener(move |view, _, _, cx| {
                                                view.disconnect_device(&dev_disconnect, cx);
                                            }),
                                        )
                                        .child("Disconnect"),
                                ),
                        )
                }))
                .when(has_both, |el| {
                    el.child(div().w_full().h(px(1.)).my(px(6.)).bg(rgb(palette.border)))
                })
                .children(other_devices.into_iter().enumerate().map(|(idx, dev)| {
                    let paired = dev.paired;
                    let dev_connect = dev.clone();
                    let dev_forget = dev.clone();
                    div()
                        .id(("bt-row", idx))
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
                                view.connect_device(&dev_connect, cx);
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
                                        .text_color(rgb(if paired {
                                            palette.fg
                                        } else {
                                            palette.muted
                                        }))
                                        .child(device_icon(&dev.icon_kind)),
                                )
                                .child(
                                    div()
                                        .flex_1()
                                        .min_w_0()
                                        .truncate()
                                        .text_size(px(13.))
                                        .font_weight(if paired {
                                            FontWeight::MEDIUM
                                        } else {
                                            FontWeight::NORMAL
                                        })
                                        .text_color(rgb(palette.fg))
                                        .child(dev.name.clone()),
                                ),
                        )
                        .child(
                            div()
                                .flex()
                                .items_center()
                                .gap(px(6.))
                                .flex_shrink_0()
                                .when(paired, |el| {
                                    el.child(
                                        div()
                                            .id(("bt-forget", idx))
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
                                                    view.forget_device(&dev_forget, cx);
                                                }),
                                            )
                                            .child("\u{e872}"),
                                    )
                                })
                                .child(
                                    div()
                                        .text_size(px(11.))
                                        .text_color(rgb(palette.muted))
                                        .child(if paired { "Connect" } else { "Pair" }),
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
                    .child(body),
            )
    }
}

fn device_icon(kind: &str) -> &'static str {
    match kind {
        "audio-headphones" => "\u{f01f}",
        "audio-headset" => "\u{e310}",
        "audio-card" => "\u{e32d}",
        "input-keyboard" => "\u{e312}",
        "input-mouse" | "input-gaming" => "\u{e323}",
        _ => "\u{e1b1}",
    }
}

fn run_bluetoothctl(args: &[&str]) -> Result<(), String> {
    let output = Command::new("bluetoothctl")
        .args(args)
        .output()
        .map_err(|e| format!("Failed to run bluetoothctl: {e}"))?;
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
            format!("bluetoothctl {} failed", args.join(" "))
        })
    }
}

fn query_bluetooth() -> BluetoothState {
    let Ok(bus) = gio::bus_get_sync(gio::BusType::System, gio::Cancellable::NONE) else {
        return BluetoothState::default();
    };
    let Ok(reply) = bus.call_sync(
        Some("org.bluez"),
        "/",
        "org.freedesktop.DBus.ObjectManager",
        "GetManagedObjects",
        None,
        None,
        gio::DBusCallFlags::NONE,
        600,
        gio::Cancellable::NONE,
    ) else {
        return BluetoothState::default();
    };
    let Some((objects,)) = reply.get::<(HashMap<ObjectPath, Interfaces>,)>() else {
        return BluetoothState::default();
    };

    let adapters: Vec<_> = objects
        .values()
        .filter_map(|ifaces| ifaces.get("org.bluez.Adapter1"))
        .collect();
    let has_adapter = !adapters.is_empty();
    let powered = adapters
        .iter()
        .any(|a| a.get("Powered").and_then(Variant::get) == Some(true));

    let mut devices: Vec<BluetoothDevice> = objects
        .values()
        .filter_map(|ifaces| {
            let dev = ifaces.get("org.bluez.Device1")?;
            let address: String = dev.get("Address").and_then(Variant::get)?;
            let name: String = dev
                .get("Alias")
                .or_else(|| dev.get("Name"))
                .and_then(Variant::get)
                .unwrap_or_else(|| address.clone());
            // Skip unnamed raw MAC-only BLE beacons unless already paired.
            let paired = dev.get("Paired").and_then(Variant::get).unwrap_or(false);
            let connected = dev.get("Connected").and_then(Variant::get).unwrap_or(false);
            if !paired && !connected && name == address.replace(':', "-") {
                return None;
            }
            let icon_kind: String = dev.get("Icon").and_then(Variant::get).unwrap_or_default();
            let battery = ifaces
                .get("org.bluez.Battery1")
                .and_then(|b| b.get("Percentage"))
                .and_then(Variant::get::<u8>);
            Some(BluetoothDevice {
                address,
                name,
                icon_kind,
                connected,
                paired,
                battery,
            })
        })
        .collect();

    devices.sort_by(|a, b| {
        b.connected
            .cmp(&a.connected)
            .then_with(|| b.paired.cmp(&a.paired))
            .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
    });

    BluetoothState {
        powered,
        has_adapter,
        devices,
    }
}
