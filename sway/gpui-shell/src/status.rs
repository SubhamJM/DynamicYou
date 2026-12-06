use std::{collections::HashMap, fs, path::Path};

use gio::glib::{
    Variant,
    variant::{ObjectPath, ToVariant},
};

use crate::command_output;

type Interfaces = HashMap<String, HashMap<String, Variant>>;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Tone {
    Normal,
    Muted,
    Accent,
    Urgent,
}

#[derive(Clone, PartialEq, Eq)]
pub struct Media {
    pub playing: bool,
    pub text: String,
}

#[derive(Clone, PartialEq, Eq)]
pub struct Reading {
    pub icon: &'static str,
    pub label: String,
    pub value: Option<String>,
    pub tone: Tone,
}

impl Reading {
    fn icon(icon: &'static str, label: impl Into<String>, tone: Tone) -> Self {
        Self {
            icon,
            label: label.into(),
            value: None,
            tone,
        }
    }

    fn measured(icon: &'static str, label: &str, value: String, tone: Tone) -> Self {
        Self {
            icon,
            label: format!("{label}: {value}"),
            value: Some(value),
            tone,
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Profile {
    Saver,
    Balanced,
    Performance,
}

#[derive(Clone, PartialEq, Eq)]
pub struct Status {
    pub cpu: Reading,
    pub ram: Reading,
    pub disk: Reading,
    pub night: Reading,
    pub dnd: bool,
    pub keep_awake: bool,
    pub power: Reading,
    pub profile: Profile,
    pub brightness: Reading,
    pub brightness_pct: Option<u8>,
    pub battery: Reading,
    pub wifi: Reading,
    pub bluetooth: Reading,
    pub sound: Reading,
    pub volume_pct: Option<u8>,
    pub muted: bool,
}

#[derive(Default)]
pub struct Sampler {
    previous_cpu: Option<(u64, u64)>,
    bus: Option<gio::DBusConnection>,
}

impl Sampler {
    pub fn sample(&mut self) -> Status {
        if self.bus.is_none() {
            self.bus = gio::bus_get_sync(gio::BusType::System, gio::Cancellable::NONE).ok();
        }
        let profile = self.power_profile();
        let power = match profile {
            Profile::Saver => Reading::icon("\u{ec1a}", "Power profile: Power Saver", Tone::Muted),
            Profile::Balanced => Reading::icon("\u{e29c}", "Power profile: Balanced", Tone::Normal),
            Profile::Performance => {
                Reading::icon("\u{ea05}", "Power profile: Performance", Tone::Accent)
            }
        };
        let user_uid = uid();
        let night = if command_output("pgrep", &["-u", &user_uid, "-x", "wlsunset"]).is_some() {
            Reading::icon("\u{e1f9}", "Night light on", Tone::Accent)
        } else {
            Reading::icon("\u{eb76}", "Night light off", Tone::Muted)
        };
        let dnd = command_output("makoctl", &["mode"])
            .is_some_and(|out| out.lines().any(|line| line.trim() == "do-not-disturb"));
        let keep_awake = command_output(
            "pgrep",
            &["-u", &user_uid, "-f", "systemd-inhibit.*zenith-keep-awake"],
        )
        .is_some();
        let (brightness_reading, brightness_pct) = brightness();
        let (sound_reading, volume_pct, muted) = sound();
        Status {
            cpu: vital("\u{e322}", "CPU", self.cpu()),
            ram: vital("\u{f7a3}", "RAM", ram()),
            disk: vital("\u{f80e}", "Disk", disk()),
            night,
            dnd,
            keep_awake,
            power,
            profile,
            brightness: brightness_reading,
            brightness_pct,
            battery: battery(),
            wifi: wifi(),
            bluetooth: self.bluetooth(),
            sound: sound_reading,
            volume_pct,
            muted,
        }
    }

    fn cpu(&mut self) -> Option<u64> {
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
        let total: u64 = values.iter().sum();
        let previous = self.previous_cpu.replace((total, idle));
        let (previous_total, previous_idle) = previous.unwrap_or((total, idle));
        let elapsed = total.saturating_sub(previous_total);
        let busy = elapsed.saturating_sub(idle.saturating_sub(previous_idle));
        Some(percentage(busy, elapsed).unwrap_or(0))
    }

    fn power_profile(&self) -> Profile {
        let interface = "org.freedesktop.UPower.PowerProfiles";
        let reply = self.bus.as_ref().and_then(|bus| {
            bus.call_sync(
                Some(interface),
                "/org/freedesktop/UPower/PowerProfiles",
                "org.freedesktop.DBus.Properties",
                "Get",
                Some(&(interface, "ActiveProfile").to_variant()),
                None,
                gio::DBusCallFlags::NONE,
                300,
                gio::Cancellable::NONE,
            )
            .ok()
        });
        match reply
            .and_then(|reply| reply.get::<(Variant,)>())
            .and_then(|(value,)| value.get::<String>())
            .as_deref()
        {
            Some("power-saver") => Profile::Saver,
            Some("performance") => Profile::Performance,
            _ => Profile::Balanced,
        }
    }

    fn bluetooth(&self) -> Reading {
        let off = Reading::icon("\u{e1a9}", "Bluetooth off", Tone::Muted);
        let Some(bus) = &self.bus else { return off };
        let Ok(reply) = bus.call_sync(
            Some("org.bluez"),
            "/",
            "org.freedesktop.DBus.ObjectManager",
            "GetManagedObjects",
            None,
            None,
            gio::DBusCallFlags::NONE,
            400,
            gio::Cancellable::NONE,
        ) else {
            return off;
        };
        let Some((objects,)) = reply.get::<(HashMap<ObjectPath, Interfaces>,)>() else {
            return off;
        };
        let powered = objects
            .values()
            .filter_map(|interfaces| interfaces.get("org.bluez.Adapter1"))
            .any(|adapter| adapter.get("Powered").and_then(Variant::get) == Some(true));
        if !powered {
            return off;
        }
        let connected = objects
            .values()
            .filter_map(|interfaces| interfaces.get("org.bluez.Device1"))
            .find(|device| device.get("Connected").and_then(Variant::get) == Some(true));
        let Some(device) = connected else {
            return Reading::icon("\u{e1a7}", "Bluetooth on", Tone::Normal);
        };
        let label: String = device
            .get("Alias")
            .or_else(|| device.get("Name"))
            .and_then(Variant::get)
            .unwrap_or_else(|| "Device".to_owned());
        Reading::icon(
            "\u{e1a8}",
            format!("Bluetooth connected to {label}"),
            Tone::Accent,
        )
    }
}

pub fn media_now() -> Option<Media> {
    let raw = command_output(
        "playerctl",
        &["metadata", "--format", "{{status}}\t{{artist}}\t{{title}}"],
    )?;
    parse_media(&raw)
}

pub fn parse_media(line: &str) -> Option<Media> {
    let mut parts = line.trim().splitn(3, '\t');
    let status = parts.next()?.trim();
    if !matches!(status, "Playing" | "Paused") {
        return None;
    }
    let artist = parts.next().unwrap_or("").trim();
    let title = parts.next().unwrap_or("").trim();
    let text = match (artist.is_empty(), title.is_empty()) {
        (false, false) => format!("{artist} — {title}"),
        (true, false) => title.to_owned(),
        (false, true) => artist.to_owned(),
        (true, true) => return None,
    };
    Some(Media {
        playing: status == "Playing",
        text,
    })
}

fn uid() -> String {
    fs::read_to_string("/proc/self/status")
        .ok()
        .and_then(|status| {
            status.lines().find_map(|line| {
                line.strip_prefix("Uid:")
                    .and_then(|value| value.split_whitespace().next())
                    .map(str::to_owned)
            })
        })
        .unwrap_or_default()
}

fn percentage(value: u64, total: u64) -> Option<u64> {
    (total != 0).then(|| (100. * value as f64 / total as f64).round().clamp(0., 100.) as u64)
}

fn vital(icon: &'static str, label: &str, value: Option<u64>) -> Reading {
    match value {
        Some(percent) => Reading::measured(
            icon,
            label,
            format!("{percent}%"),
            if percent >= 90 {
                Tone::Urgent
            } else {
                Tone::Normal
            },
        ),
        None => Reading::icon(icon, format!("{label} unavailable"), Tone::Muted),
    }
}

fn ram() -> Option<u64> {
    let info = fs::read_to_string("/proc/meminfo").ok()?;
    let value = |field| {
        info.lines()
            .find_map(|line| line.strip_prefix(field))?
            .split_whitespace()
            .next()?
            .parse::<u64>()
            .ok()
    };
    let total = value("MemTotal:")?;
    percentage(total.saturating_sub(value("MemAvailable:")?), total)
}

fn disk() -> Option<u64> {
    command_output("df", &["-P", "/"])?
        .lines()
        .nth(1)?
        .split_whitespace()
        .nth(4)?
        .trim_end_matches('%')
        .parse()
        .ok()
}

fn brightness() -> (Reading, Option<u8>) {
    let mut devices: Vec<_> = fs::read_dir("/sys/class/backlight")
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| entry.path())
        .collect();
    devices.sort();
    let Some(path) = devices
        .iter()
        .find(|p| p.file_name().and_then(|n| n.to_str()) == Some("intel_backlight"))
        .or_else(|| devices.first())
    else {
        return (
            Reading::icon("\u{e1ac}", "Brightness unavailable", Tone::Muted),
            None,
        );
    };
    let read_u64 = |name| {
        fs::read_to_string(path.join(name))
            .ok()
            .and_then(|v| v.trim().parse::<u64>().ok())
    };
    let Some((current, max)) = read_u64("brightness").zip(read_u64("max_brightness")) else {
        return (
            Reading::icon("\u{e1ac}", "Brightness unavailable", Tone::Muted),
            None,
        );
    };
    let Some(pct) = percentage(current, max) else {
        return (
            Reading::icon("\u{e1ac}", "Brightness unavailable", Tone::Muted),
            None,
        );
    };
    let pct = pct.min(100) as u8;
    let icon = match pct {
        0..=33 => "\u{e1ad}",
        34..=66 => "\u{e1ae}",
        _ => "\u{e1ac}",
    };
    (
        Reading::measured(icon, "Brightness", format!("{pct}%"), Tone::Normal),
        Some(pct),
    )
}

fn battery() -> Reading {
    let mut batteries: Vec<_> = fs::read_dir("/sys/class/power_supply")
        .into_iter()
        .flatten()
        .flatten()
        .filter(|entry| entry.file_name().to_string_lossy().starts_with("BAT"))
        .map(|entry| entry.path())
        .collect();
    batteries.sort();
    let Some(path) = batteries.first() else {
        return Reading::icon("\u{e63c}", "AC power", Tone::Normal);
    };
    let capacity = fs::read_to_string(path.join("capacity"))
        .ok()
        .and_then(|value| value.trim().parse::<u8>().ok());
    let Some(capacity) = capacity else {
        return Reading::icon("\u{e1a6}", "Battery level unavailable", Tone::Muted);
    };
    let state = fs::read_to_string(path.join("status")).unwrap_or_default();
    // Material Symbols battery_0_bar through battery_full.
    let levels = [
        "\u{ebdc}", "\u{ebd9}", "\u{ebe0}", "\u{ebdd}", "\u{ebe2}", "\u{ebd4}", "\u{ebd2}",
        "\u{e1a4}",
    ];
    let level = (usize::from(capacity.min(100)) * (levels.len() - 1) + 50) / 100;
    let (icon, label, tone) = match state.trim() {
        "Charging" => ("\u{e1a3}", "Battery charging", Tone::Accent),
        "Not charging" => (levels[level], "Battery on AC power", Tone::Normal),
        "Full" => (levels[level], "Battery full", Tone::Normal),
        "Discharging" if capacity <= 15 => (levels[level], "Battery low", Tone::Urgent),
        _ => (levels[level], "Battery", Tone::Normal),
    };
    Reading::measured(icon, label, format!("{capacity}%"), tone)
}

fn wifi() -> Reading {
    if let Ok(wireless) = fs::read_to_string("/proc/net/wireless")
        && let Some(link) = wireless.lines().skip(2).find_map(|line| {
            line.split_whitespace()
                .nth(2)?
                .trim_end_matches('.')
                .parse::<f64>()
                .ok()
        })
    {
        let percentage = (link * 100. / 70.).round().clamp(0., 100.) as u8;
        let icon = match percentage {
            0..=25 => "\u{ebe4}",  // network_wifi_1_bar
            26..=50 => "\u{ebd6}", // network_wifi_2_bar
            51..=75 => "\u{ebe1}", // network_wifi_3_bar
            _ => "\u{e63e}",       // wifi
        };
        return Reading::measured(icon, "Wi-Fi signal", format!("{percentage}%"), Tone::Normal);
    }
    let wired = fs::read_dir(Path::new("/sys/class/net"))
        .into_iter()
        .flatten()
        .flatten()
        .any(|entry| {
            let name = entry.file_name();
            let name = name.to_string_lossy();
            name != "lo"
                && !name.starts_with("wl")
                && fs::read_to_string(entry.path().join("operstate"))
                    .is_ok_and(|state| state.trim() == "up")
        });
    if wired {
        Reading::icon("\u{eb2f}", "Ethernet connected", Tone::Normal)
    } else {
        Reading::icon("\u{e648}", "Wi-Fi disconnected", Tone::Muted)
    }
}

fn sound() -> (Reading, Option<u8>, bool) {
    let volume =
        command_output("wpctl", &["get-volume", "@DEFAULT_AUDIO_SINK@"]).unwrap_or_default();
    let muted = volume.contains("[MUTED]");
    let parsed = volume
        .split_whitespace()
        .nth(1)
        .and_then(|value| value.parse::<f64>().ok())
        .map(|v| (v * 100.).round().clamp(0., 100.) as u8);
    if muted {
        return (
            Reading::icon("\u{e04f}", "Volume muted", Tone::Muted),
            parsed,
            true,
        );
    }
    match parsed {
        Some(pct) => {
            let icon = if pct == 0 {
                "\u{e04e}"
            } else if pct <= 50 {
                "\u{e04d}"
            } else {
                "\u{e050}"
            };
            (
                Reading::measured(icon, "Volume", format!("{pct}%"), Tone::Normal),
                Some(pct),
                false,
            )
        }
        None => (
            Reading::icon("\u{e04f}", "Volume unavailable", Tone::Muted),
            None,
            false,
        ),
    }
}
