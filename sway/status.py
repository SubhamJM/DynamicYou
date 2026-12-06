#!/usr/bin/python3
"""Lightweight swaybar JSON status provider with IPC workspace sync for Zenith Sway."""
import json
import os
from pathlib import Path
import re
import select
import signal
import socket
import struct
import subprocess
import sys
import time

import gi

gi.require_version("Pango", "1.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Gio, GLib, Pango, PangoCairo
import cairo

SWAY_DIR = Path(__file__).resolve().parent
PALETTE_PATH = SWAY_DIR / "palette.conf"
ACTION_BIN = SWAY_DIR / "action"
REFRESH_INTERVAL = 5.0
UID = os.getuid()
IPC_MAGIC = b"i3-ipc"
IPC_GET_WORKSPACES = 1
IPC_SUBSCRIBE = 2
IPC_GET_OUTPUTS = 3


class SwayIPC:
    def __init__(self):
        self.sock_path = os.environ.get("SWAYSOCK", "")
        self.sub_sock = None
        self._connect_sub()

    def _connect_sub(self):
        if not self.sock_path:
            return
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(self.sock_path)
            payload = json.dumps(["workspace", "output"]).encode()
            s.sendall(IPC_MAGIC + struct.pack("<II", len(payload), IPC_SUBSCRIBE) + payload)
            self._recv_exact(s)
            s.setblocking(False)
            self.sub_sock = s
        except OSError:
            self.sub_sock = None

    @staticmethod
    def _recv_exact(sock):
        hdr = b""
        while len(hdr) < 14:
            chunk = sock.recv(14 - len(hdr))
            if not chunk:
                raise OSError("IPC closed")
            hdr += chunk
        _magic, length, mtype = struct.unpack("<6sII", hdr)
        body = b""
        while len(body) < length:
            chunk = sock.recv(length - len(body))
            if not chunk:
                raise OSError("IPC closed")
            body += chunk
        return mtype, json.loads(body.decode("utf-8", errors="replace"))

    def query(self, msg_type):
        if not self.sock_path:
            return None
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(1.0)
                s.connect(self.sock_path)
                s.sendall(IPC_MAGIC + struct.pack("<II", 0, msg_type))
                _t, data = self._recv_exact(s)
                return data
        except OSError:
            return None

    def drain_events(self):
        if self.sub_sock is None:
            return False
        got = False
        while True:
            try:
                hdr = self.sub_sock.recv(14, socket.MSG_PEEK)
                if len(hdr) < 14:
                    break
                self._recv_exact(self.sub_sock)
                got = True
            except BlockingIOError:
                break
            except OSError:
                try:
                    self.sub_sock.close()
                except OSError:
                    pass
                self.sub_sock = None
                self._connect_sub()
                got = True
                break
        return got


class StatusProvider:
    def __init__(self):
        self.colors = {
            "bg": "#141b18",
            "fg": "#e1ebe3",
            "accent": "#88b196",
            "muted": "#adbfaf",
            "border": "#42574b",
            "urgent": "#ffb4ab",
            "ink": "#101014",
        }
        self._palette_mtime = 0.0
        self._load_palette()

        self.ipc = SwayIPC()
        self.output_width = self._query_output_width()

        surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, 1, 1)
        self._cairo_ctx = cairo.Context(surf)
        self._pango_layout = PangoCairo.create_layout(self._cairo_ctx)
        self._pango_layout.set_font_description(Pango.FontDescription("Readex Pro 10"))

        self.clock_width = max(self._measure_text("Wed 30  23:59") + 10, 104)
        self.distro_width = max(self._measure_text("\U000f08c7") + 14, 30)

        self._prev_cpu = None
        self._dbus = None
        self.refresh_requested = False

    def _load_palette(self):
        try:
            st = PALETTE_PATH.stat()
        except OSError:
            return
        if st.st_mtime <= self._palette_mtime:
            return
        self._palette_mtime = st.st_mtime
        for line in PALETTE_PATH.read_text().splitlines():
            m = re.match(r"^\s*set\s+\$theme_(\w+)\s+(#[0-9a-fA-F]{6})\s*$", line)
            if m and m.group(1) in self.colors:
                self.colors[m.group(1)] = m.group(2).lower()

    def _query_output_width(self):
        outputs = self.ipc.query(IPC_GET_OUTPUTS)
        if isinstance(outputs, list):
            for o in outputs:
                if o.get("focused") and o.get("rect", {}).get("width"):
                    return int(o["rect"]["width"])
            for o in outputs:
                if o.get("active") and o.get("rect", {}).get("width"):
                    return int(o["rect"]["width"])
        return 1920

    def _measure_text(self, text):
        self._pango_layout.set_text(text, -1)
        w, _h = self._pango_layout.get_pixel_size()
        return w

    def _get_dbus(self):
        if self._dbus is None:
            try:
                self._dbus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
            except Exception:
                self._dbus = None
        return self._dbus

    def _read_workspaces(self):
        ws_list = self.ipc.query(IPC_GET_WORKSPACES)
        if not isinstance(ws_list, list):
            return []
        return sorted(ws_list, key=lambda w: (w.get("num", 0), w.get("name", "")))

    def _read_cpu(self):
        try:
            fields = Path("/proc/stat").read_text().splitlines()[0].split()[1:]
            vals = [int(v) for v in fields]
            idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
            total = sum(vals)
            if self._prev_cpu is None:
                self._prev_cpu = (total, idle)
                return "CPU 0%", self.colors["fg"]
            prev_total, prev_idle = self._prev_cpu
            self._prev_cpu = (total, idle)
            dt = total - prev_total
            di = idle - prev_idle
            pct = max(0, min(100, round((dt - di) * 100.0 / dt))) if dt > 0 else 0
            color = self.colors["urgent"] if pct >= 90 else self.colors["fg"]
            return f"CPU {pct}%", color
        except OSError:
            return "CPU --", self.colors["muted"]

    def _read_ram(self):
        try:
            total = avail = 0
            for line in Path("/proc/meminfo").read_text().splitlines():
                if line.startswith("MemTotal:"):
                    total = int(line.split()[1])
                elif line.startswith("MemAvailable:"):
                    avail = int(line.split()[1])
                if total and avail:
                    break
            pct = max(0, min(100, round((total - avail) * 100.0 / total))) if total > 0 else 0
            color = self.colors["urgent"] if pct >= 90 else self.colors["fg"]
            return f"RAM {pct}%", color
        except OSError:
            return "RAM --", self.colors["muted"]

    def _read_disk(self):
        try:
            st = os.statvfs("/")
            used = st.f_blocks - st.f_bfree
            total_nonroot = used + st.f_bavail
            pct = max(0, min(100, round(used * 100.0 / total_nonroot))) if total_nonroot > 0 else 0
            color = self.colors["urgent"] if pct >= 90 else self.colors["fg"]
            return f"Disk {pct}%", color
        except OSError:
            return "Disk --", self.colors["muted"]

    def _night_light_active(self):
        try:
            with os.scandir("/proc") as it:
                for entry in it:
                    if not entry.name.isdigit():
                        continue
                    try:
                        if entry.stat().st_uid != UID:
                            continue
                        if Path(entry.path, "comm").read_text().strip() == "wlsunset":
                            return True
                    except OSError:
                        continue
        except OSError:
            pass
        return False

    def _read_power_profile(self):
        bus = self._get_dbus()
        if bus is None:
            return "Balanced", self.colors["fg"]
        try:
            res = bus.call_sync(
                "org.freedesktop.UPower.PowerProfiles",
                "/org/freedesktop/UPower/PowerProfiles",
                "org.freedesktop.DBus.Properties",
                "Get",
                GLib.Variant("(ss)", ("org.freedesktop.UPower.PowerProfiles", "ActiveProfile")),
                GLib.VariantType("(v)"),
                Gio.DBusCallFlags.NONE,
                300,
                None,
            )
            prof = str(res.unpack()[0])
            if prof == "power-saver":
                return "Saver", self.colors["muted"]
            if prof == "performance":
                return "Perf", self.colors["accent"]
            return "Balanced", self.colors["fg"]
        except Exception:
            return "Balanced", self.colors["fg"]

    def _read_battery(self):
        bats = sorted(Path("/sys/class/power_supply").glob("BAT*"))
        if not bats:
            return "AC", self.colors["fg"]
        bat = bats[0]
        try:
            status = (bat / "status").read_text().strip()
        except OSError:
            status = "Unknown"
        try:
            cap = int((bat / "capacity").read_text().strip())
        except (OSError, ValueError):
            cap = 0

        if status == "Charging":
            return f"Chg {cap}%", self.colors["accent"]
        if status == "Discharging":
            color = self.colors["urgent"] if cap <= 15 else self.colors["fg"]
            return f"Bat {cap}%", color
        if status == "Not charging":
            return f"AC {cap}%", self.colors["fg"]
        if status == "Full":
            return f"Full {cap}%", self.colors["fg"]
        return f"Bat {cap}%", self.colors["fg"]

    def _read_wifi(self):
        try:
            lines = Path("/proc/net/wireless").read_text().splitlines()[2:]
            for line in lines:
                parts = line.split()
                if len(parts) >= 3:
                    link = float(parts[2].rstrip("."))
                    pct = max(0, min(100, round(link * 100.0 / 70.0)))
                    return f"Wi-Fi {pct}%", self.colors["fg"]
        except OSError:
            pass
        try:
            for iface in Path("/sys/class/net").iterdir():
                if iface.name == "lo" or iface.name.startswith("wl"):
                    continue
                if (iface / "operstate").read_text().strip() == "up":
                    return "LAN", self.colors["fg"]
        except OSError:
            pass
        return "Wi-Fi Off", self.colors["muted"]

    def _read_bluetooth(self):
        bus = self._get_dbus()
        if bus is None:
            return "BT Off", self.colors["muted"]
        try:
            res = bus.call_sync(
                "org.bluez",
                "/",
                "org.freedesktop.DBus.ObjectManager",
                "GetManagedObjects",
                None,
                GLib.VariantType("(a{oa{sa{sv}}})"),
                Gio.DBusCallFlags.NONE,
                400,
                None,
            )
            objs = res.unpack()[0]
            powered = False
            connected = []
            for ifaces in objs.values():
                adapter = ifaces.get("org.bluez.Adapter1")
                if adapter and adapter.get("Powered"):
                    powered = True
                dev = ifaces.get("org.bluez.Device1")
                if dev and dev.get("Connected"):
                    name = dev.get("Alias") or dev.get("Name") or "Device"
                    connected.append(str(name))
            if not powered:
                return "BT Off", self.colors["muted"]
            if connected:
                label = connected[0]
                if len(label) > 12:
                    label = label[:11] + "…"
                return f"BT {label}", self.colors["accent"]
            return "BT On", self.colors["fg"]
        except Exception:
            self._dbus = None
            return "BT Off", self.colors["muted"]

    def _read_sound(self):
        try:
            out = subprocess.check_output(
                ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"],
                text=True,
                timeout=0.5,
                stderr=subprocess.DEVNULL,
            ).strip()
            if "[MUTED]" in out:
                return "Muted", self.colors["muted"]
            m = re.search(r"([0-9]+(?:\.[0-9]+)?)", out)
            if m:
                pct = round(float(m.group(1)) * 100)
                return f"Vol {pct}%", self.colors["fg"]
        except Exception:
            pass
        return "Vol --", self.colors["muted"]

    def build_blocks(self):
        self._load_palette()
        blocks = []

        # 1. Far-left distro logo
        blocks.append({
            "name": "distro",
            "full_text": "\U000f08c7",
            "color": self.colors["accent"],
            "min_width": self.distro_width,
            "align": "center",
            "separator": False,
            "separator_block_width": 4,
        })
        left_w = self.distro_width + 4

        # 2. Workspaces immediately after distro logo
        for ws in self._read_workspaces():
            name = str(ws.get("name", ws.get("num", "?")))
            btn_w = max(24, self._measure_text(name) + 14)
            if ws.get("urgent"):
                bg, fg = self.colors["urgent"], self.colors["bg"]
            elif ws.get("focused"):
                bg, fg = self.colors["accent"], self.colors["ink"]
            elif ws.get("visible"):
                bg, fg = self.colors["border"], self.colors["fg"]
            else:
                bg, fg = self.colors["bg"], self.colors["muted"]

            blocks.append({
                "name": "workspace",
                "instance": name,
                "full_text": name,
                "color": fg,
                "background": bg,
                "border": self.colors["bg"],
                "border_top": 1,
                "border_bottom": 1,
                "border_left": 1,
                "border_right": 1,
                "min_width": btn_w,
                "align": "center",
                "separator": False,
                "separator_block_width": 2,
            })
            left_w += btn_w + 2

        # 3. Right corner blocks (order: vitals · night · power · battery · wifi · bluetooth · sound)
        cpu_text, cpu_color = self._read_cpu()
        ram_text, ram_color = self._read_ram()
        disk_text, disk_color = self._read_disk()
        night_on = self._night_light_active()
        night_text = "Night On" if night_on else "Night Off"
        night_color = self.colors["accent"] if night_on else self.colors["muted"]
        power_text, power_color = self._read_power_profile()
        bat_text, bat_color = self._read_battery()
        wifi_text, wifi_color = self._read_wifi()
        bt_text, bt_color = self._read_bluetooth()
        sound_text, sound_color = self._read_sound()

        sep_w = 14
        right_items = [
            ("cpu", cpu_text, cpu_color, True, sep_w),
            ("ram", ram_text, ram_color, True, sep_w),
            ("disk", disk_text, disk_color, True, sep_w),
            ("night_light", night_text, night_color, True, sep_w),
            ("power", power_text, power_color, True, sep_w),
            ("battery", bat_text, bat_color, True, sep_w),
            ("wifi", wifi_text, wifi_color, True, sep_w),
            ("bluetooth", bt_text, bt_color, True, sep_w),
            ("sound", sound_text, sound_color, False, 8),
        ]

        right_blocks = []
        right_w = 0
        for name, text, color, has_sep, sbw in right_items:
            w = self._measure_text(text) + 2
            right_blocks.append({
                "name": name,
                "full_text": text,
                "color": color,
                "min_width": w,
                "align": "center",
                "separator": has_sep,
                "separator_block_width": sbw,
            })
            right_w += w + sbw

        # 4. Centered clock + balanced spacers
        half = self.output_width / 2.0
        half_clock = self.clock_width / 2.0
        spacer_right = max(8, int(half - half_clock - right_w) + 7)
        spacer_left = max(8, int(half - half_clock - left_w) - 11)

        blocks.append({
            "name": "spacer_left",
            "full_text": " ",
            "separator": False,
            "separator_block_width": 0,
            "min_width": spacer_left,
        })
        blocks.append({
            "name": "clock",
            "full_text": time.strftime("%a %d  %H:%M"),
            "color": self.colors["fg"],
            "min_width": self.clock_width,
            "align": "center",
            "separator": False,
            "separator_block_width": 0,
        })
        blocks.append({
            "name": "spacer_right",
            "full_text": " ",
            "separator": False,
            "separator_block_width": 0,
            "min_width": spacer_right,
        })
        blocks.extend(right_blocks)
        return blocks

    def handle_click(self, payload):
        name = payload.get("name")
        btn = payload.get("button")

        if name == "workspace":
            ws_name = payload.get("instance", "")
            if btn == 1 and ws_name:
                subprocess.run(["swaymsg", "-q", "workspace", ws_name], check=False)
            elif btn == 4:
                subprocess.Popen([str(ACTION_BIN), "step", "focus", "-1"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif btn == 5:
                subprocess.Popen([str(ACTION_BIN), "step", "focus", "1"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return

        if name == "sound":
            if btn == 1:
                subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], check=False)
                self.refresh_requested = True
            elif btn == 4:
                subprocess.run(["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", "5%+"], check=False)
                self.refresh_requested = True
            elif btn == 5:
                subprocess.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"], check=False)
                self.refresh_requested = True
            return

        if btn != 1:
            return

        if name == "distro":
            subprocess.Popen([str(ACTION_BIN), "apps"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        elif name in ("cpu", "ram", "disk"):
            subprocess.Popen(["kitty", "--class", "sway-task-manager", "-e", "btop"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        elif name == "night_light":
            subprocess.run([str(ACTION_BIN), "night-light", "toggle"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            self.refresh_requested = True
        elif name == "power":
            order = ["power-saver", "balanced", "performance"]
            cur, _ = self._read_power_profile()
            cur_map = {"Saver": "power-saver", "Balanced": "balanced", "Perf": "performance"}
            cur_key = cur_map.get(cur, "balanced")
            nxt = order[(order.index(cur_key) + 1) % len(order)]
            subprocess.run(["powerprofilesctl", "set", nxt], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            self.refresh_requested = True
        elif name == "battery":
            subprocess.Popen([str(ACTION_BIN), "controls"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        elif name == "wifi":
            subprocess.Popen(["kitty", "-e", "nmtui"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        elif name == "bluetooth":
            subprocess.Popen(["blueman-manager"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def main():
    provider = StatusProvider()

    def on_sigusr1(_signum, _frame):
        provider.output_width = provider._query_output_width()
        provider.refresh_requested = True

    signal.signal(signal.SIGUSR1, on_sigusr1)

    sys.stdout.write(json.dumps({"version": 1, "click_events": True}) + "\n[\n")
    sys.stdout.flush()

    stdin_fd = sys.stdin.fileno()
    os.set_blocking(stdin_fd, False)
    buf = ""
    next_tick = 0.0

    while True:
        if provider.ipc.drain_events():
            provider.output_width = provider._query_output_width()
            provider.refresh_requested = True

        now = time.monotonic()
        if provider.refresh_requested or now >= next_tick:
            provider.refresh_requested = False
            blocks = provider.build_blocks()
            sys.stdout.write(json.dumps(blocks) + ",\n")
            sys.stdout.flush()
            next_tick = time.monotonic() + REFRESH_INTERVAL

        timeout = max(0.05, next_tick - time.monotonic())
        fds = [stdin_fd]
        if provider.ipc.sub_sock is not None:
            fds.append(provider.ipc.sub_sock.fileno())
        try:
            rlist, _, _ = select.select(fds, [], [], timeout)
        except InterruptedError:
            continue

        if stdin_fd in rlist:
            try:
                chunk = os.read(stdin_fd, 4096).decode("utf-8", errors="ignore")
            except BlockingIOError:
                chunk = ""
            if not chunk:
                break
            buf += chunk
            while "\n" in buf:
                line, buf = buf.split("\n", 1)
                line = line.strip().lstrip(",[")
                if not line or line == "]":
                    continue
                try:
                    event = json.loads(line)
                    if isinstance(event, dict):
                        provider.handle_click(event)
                except json.JSONDecodeError:
                    continue


if __name__ == "__main__":
    main()
