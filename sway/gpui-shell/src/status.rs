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
pub struct Reading(pub String, pub Tone);

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Profile {
    Saver,
    Balanced,
    Performance,
}

impl Profile {
    pub fn next(self) -> &'static str {
        match self {
            Self::Saver => "balanced",
            Self::Balanced => "performance",
            Self::Performance => "power-saver",
        }
    }
}

#[derive(Clone, PartialEq, Eq)]
pub struct Status {
    pub cpu: Reading,
    pub ram: Reading,
    pub disk: Reading,
    pub night: Reading,
    pub power: Reading,
    pub profile: Profile,
    pub battery: Reading,
    pub wifi: Reading,
    pub bluetooth: Reading,
    pub sound: Reading,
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
            Profile::Saver => Reading("Power Saver".into(), Tone::Muted),
            Profile::Balanced => Reading("Balanced".into(), Tone::Normal),
            Profile::Performance => Reading("Performance".into(), Tone::Accent),
        };
        let night = if command_output("pgrep", &["-u", &uid(), "-x", "wlsunset"]).is_some() {
            Reading("Night On".into(), Tone::Accent)
        } else {
            Reading("Night Off".into(), Tone::Muted)
        };
        Status {
            cpu: vital(self.cpu()),
            ram: vital(ram()),
            disk: vital(disk()),
            night,
            power,
            profile,
            battery: battery(),
            wifi: wifi(),
            bluetooth: self.bluetooth(),
            sound: sound(),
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
        let off = Reading("BT Off".into(), Tone::Muted);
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
            return Reading("BT On".into(), Tone::Normal);
        };
        let label: String = device
            .get("Alias")
            .or_else(|| device.get("Name"))
            .and_then(Variant::get)
            .unwrap_or_else(|| "Device".to_owned());
        let label = if label.chars().count() > 12 {
            format!("{}…", label.chars().take(11).collect::<String>())
        } else {
            label
        };
        Reading(format!("BT {label}"), Tone::Accent)
    }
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

fn vital(value: Option<u64>) -> Reading {
    match value {
        Some(percent) => Reading(
            format!("{percent}%"),
            if percent >= 90 {
                Tone::Urgent
            } else {
                Tone::Normal
            },
        ),
        None => Reading("--".into(), Tone::Muted),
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
        return Reading("AC".into(), Tone::Normal);
    };
    let capacity = fs::read_to_string(path.join("capacity"))
        .ok()
        .and_then(|value| value.trim().parse::<u8>().ok());
    let Some(capacity) = capacity else {
        return Reading("Bat --".into(), Tone::Muted);
    };
    let state = fs::read_to_string(path.join("status")).unwrap_or_default();
    let (label, tone) = match state.trim() {
        "Charging" => ("Chg", Tone::Accent),
        "Not charging" => ("AC", Tone::Normal),
        "Full" => ("Full", Tone::Normal),
        "Discharging" if capacity <= 15 => ("Bat", Tone::Urgent),
        _ => ("Bat", Tone::Normal),
    };
    Reading(format!("{label} {capacity}%"), tone)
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
        return Reading(format!("Wi-Fi {percentage}%"), Tone::Normal);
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
        Reading("LAN".into(), Tone::Normal)
    } else {
        Reading("Wi-Fi Off".into(), Tone::Muted)
    }
}

fn sound() -> Reading {
    let volume =
        command_output("wpctl", &["get-volume", "@DEFAULT_AUDIO_SINK@"]).unwrap_or_default();
    if volume.contains("[MUTED]") {
        return Reading("Muted".into(), Tone::Muted);
    }
    match volume
        .split_whitespace()
        .nth(1)
        .and_then(|value| value.parse::<f64>().ok())
    {
        Some(volume) => Reading(format!("Vol {:.0}%", volume * 100.), Tone::Normal),
        None => Reading("Vol --".into(), Tone::Muted),
    }
}
