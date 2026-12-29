#!/usr/bin/env python3
"""Manage the Dynamic You Hotspot profile with NetworkManager."""

import fcntl
import getpass
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import tempfile


HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "quickshell/hotspot.json"
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "dynamic-you"
NAME = "Hotspot"


def nmcli(*args, check=True, timeout=5):
    if not shutil.which("nmcli"):
        raise RuntimeError("NetworkManager is required for hotspot sharing.")
    result = subprocess.run(
        ["nmcli", *args], capture_output=True, text=True, timeout=timeout,
        env={**os.environ, "LC_ALL": "C"},
    )
    if check and result.returncode:
        message = result.stderr.strip() or "NetworkManager couldn't update the hotspot."
        raise RuntimeError(message)
    return result


def profile_uuid():
    result = nmcli("-g", "connection.uuid,802-11-wireless.mode", "connection", "show", "id", NAME, check=False)
    if result.returncode == 10:
        return None
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "Couldn’t read the hotspot profile.")
    uuid, *mode = result.stdout.splitlines() or [""]
    if mode != ["ap"]:
        raise RuntimeError("A NetworkManager connection named Hotspot already exists in client mode.")
    return uuid


def active_interface(uuid):
    if not uuid:
        return None
    output = nmcli("-t", "-f", "UUID,DEVICE", "connection", "show", "--active").stdout
    for line in output.splitlines():
        connection, _, device = line.partition(":")
        if connection == uuid:
            return device or None
    return None


def wifi_interface():
    output = nmcli("-t", "-f", "DEVICE,TYPE,STATE", "device", "status").stdout
    # Prefer an idle radio so a separate Wi-Fi uplink stays connected.
    devices = sorted(output.splitlines(), key=lambda line: not line.endswith(":disconnected"))
    for line in devices:
        device, _, rest = line.partition(":")
        kind, _, state = rest.partition(":")
        if kind == "wifi" and state not in ("unavailable", "unmanaged"):
            capability = nmcli("-g", "WIFI-PROPERTIES.AP", "device", "show", device, check=False)
            if capability.stdout.strip() == "yes":
                return device
    raise RuntimeError("No available Wi-Fi adapter supports hotspot mode.")


def clients(interface):
    """Use station membership, never stale neighbor entries, to count peers."""
    if not interface or not shutil.which("iw"):
        return None
    try:
        result = subprocess.run(
            ["iw", "dev", interface, "station", "dump"], capture_output=True, text=True, timeout=2,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if result.returncode:
        return None

    peers = {}
    for block in re.split(r"(?m)^Station ", result.stdout)[1:]:
        address = block.partition(" ")[0].lower()
        if not re.fullmatch(r"(?:[0-9a-f]{2}:){5}[0-9a-f]{2}", address):
            continue
        signal = re.search(r"(?m)^\s*signal:\s*(-?\d+)", block)
        peers[address] = {"address": address, "ip": "", "signal": int(signal[1]) if signal else None}
    if peers and shutil.which("ip"):
        try:
            result = subprocess.run(
                ["ip", "-j", "-4", "neigh", "show", "dev", interface],
                capture_output=True, text=True, timeout=1, check=True,
            )
            for entry in json.loads(result.stdout):
                peer = peers.get(entry.get("lladdr", "").lower())
                if peer and entry.get("dst") and (not peer["ip"] or "REACHABLE" in entry.get("state", [])):
                    peer["ip"] = entry["dst"]
        except (OSError, subprocess.SubprocessError, ValueError):
            pass  # IPv4 is optional, including during DHCP.
    return sorted(peers.values(), key=lambda peer: peer["address"])


def save_config(ssid, password, compatible=False):
    CONFIG.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=CONFIG.parent, delete=False, encoding="utf-8") as file:
        temporary = Path(file.name)
        try:
            json.dump({"ssid": ssid, "password": password, "compatible": compatible}, file)
            file.flush()
            temporary.replace(CONFIG)
        finally:
            temporary.unlink(missing_ok=True)


def load_config(uuid):
    if CONFIG.is_file():
        data = json.loads(CONFIG.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            try:
                ssid, password = validate(str(data.get("ssid", "")), str(data.get("password", "")))
                return ssid, password, data.get("compatible") is True
            except ValueError:
                pass

    name = getpass.getuser().capitalize()
    ssid = name.encode("utf-8")[:24].decode("utf-8", errors="ignore") + "-Hotspot"
    password = secrets.token_urlsafe(12)
    if uuid:
        def existing(setting):
            return nmcli("-s", "-g", setting, "connection", "show", "uuid", uuid, check=False).stdout.rstrip("\n")

        ssid = existing("802-11-wireless.ssid") or ssid
        saved_password = existing("802-11-wireless-security.psk")
        if saved_password:
            password = saved_password
    save_config(ssid, password)
    return ssid, password, False


def validate(ssid, password):
    ssid = ssid.strip()
    if not ssid or len(ssid.encode("utf-8")) > 32 or any(ord(char) < 32 for char in ssid):
        raise ValueError("Enter a hotspot name of 1–32 bytes.")
    if not (re.fullmatch(r"[ -~]{8,63}", password) or re.fullmatch(r"[0-9a-fA-F]{64}", password)):
        raise ValueError("Use 8–63 printable ASCII characters or a 64-digit hexadecimal key.")
    return ssid, password


def update_credentials(uuid, ssid, password):
    nmcli("connection", "modify", "uuid", uuid,
          "802-11-wireless.ssid", ssid, "802-11-wireless-security.psk", password)


def activate_radio(uuid, device, compatible):
    band5 = nmcli("-g", "WIFI-PROPERTIES.5GHZ", "device", "show", device, check=False)
    width_setting = "802-11-wireless.channel-width"
    supports_width = nmcli("-g", width_setting, "connection", "show", "uuid", uuid, check=False).returncode == 0
    modes = []
    if not compatible and band5.stdout.strip() == "yes":
        if supports_width:
            modes.append(("a", "36", "80mhz"))
        modes.append(("a", "", "auto"))
    modes.append(("bg", "", "auto"))

    for band, channel, width in modes:
        settings = ["wifi.band", band, "wifi.channel", channel]
        if supports_width:
            settings.extend([width_setting, width])
        result = nmcli("connection", "modify", "uuid", uuid, *settings, check=False)
        if result.returncode == 0:
            result = nmcli("--wait", "15", "connection", "up", "uuid", uuid, check=False, timeout=20)
        if result.returncode == 0:
            return
        if "not authorized" in result.stderr.lower():
            break
    raise RuntimeError(result.stderr.strip() or "Could not activate the hotspot.")


def start(uuid, ssid, password, compatible=False):
    if not shutil.which("dnsmasq"):
        raise RuntimeError("Install dnsmasq to share a connection through the hotspot.")
    nmcli("radio", "wifi", "on")
    device = active_interface(uuid) or wifi_interface()
    if uuid is None:
        nmcli(
            "connection", "add", "type", "wifi", "ifname", device,
            "con-name", NAME, "autoconnect", "no", "ssid", ssid,
            "802-11-wireless.mode", "ap",
        )
        uuid = profile_uuid()
        if uuid is None:
            raise RuntimeError("NetworkManager could not create the hotspot profile.")
    nmcli(
        "connection", "modify", "uuid", uuid,
        "connection.interface-name", device,
        "802-11-wireless.ssid", ssid,
        "802-11-wireless.mode", "ap",
        "802-11-wireless-security.key-mgmt", "wpa-psk",
        "802-11-wireless-security.proto", "rsn",
        "802-11-wireless-security.pairwise", "ccmp",
        "802-11-wireless-security.group", "ccmp",
        "802-11-wireless-security.pmf", "1",
        "802-11-wireless-security.psk", password,
        "ipv4.method", "shared",
        "ipv6.method", "ignore",
    )
    activate_radio(uuid, device, compatible)
    save_config(ssid, password, compatible)
    return uuid


def run(action, provided, compatible=None):
    uuid = profile_uuid()
    interface = active_interface(uuid)
    if provided is not None:
        ssid, password = validate(*provided)
        if compatible is None:
            compatible = load_config(uuid)[2] if CONFIG.is_file() else False
    else:
        ssid, password, compatible = load_config(uuid)
    if action == "toggle":
        action = "stop" if interface else "start"
    if action == "set-band":
        if interface:
            raise RuntimeError("Stop sharing before changing the band.")
        compatible = not compatible
        save_config(ssid, password, compatible)
    elif action == "set-config":
        if uuid:
            update_credentials(uuid, ssid, password)
        save_config(ssid, password, compatible)
    elif action == "start":
        uuid = start(uuid, ssid, password, compatible)
        interface = active_interface(uuid)
    elif action == "stop" and interface:
        nmcli("connection", "down", "uuid", uuid)
        interface = active_interface(uuid)
    devices = clients(interface)
    return {
        "success": True, "ssid": ssid, "password": password,
        "active": bool(interface), "clients": len(devices) if devices is not None else None,
        "devices": devices or [], "compatible": compatible,
        "dnsmasq_installed": bool(shutil.which("dnsmasq")),
    }


def main():
    args = sys.argv[1:]
    action = args.pop(0) if args else "status"
    provided = None
    compatible = None
    try:
        if action not in ("status", "get", "config", "set-config", "set-band", "start", "stop", "toggle"):
            raise ValueError("Unknown hotspot command.")
        if args == ["--stdin"]:
            credentials = json.loads(sys.stdin.readline())
            provided = (credentials["ssid"], credentials["password"])
            compatible = credentials.get("compatible") if "compatible" in credentials else None
            if compatible is not None and not isinstance(compatible, bool):
                raise ValueError("Invalid hotspot band setting.")
        elif len(args) == 2:
            provided = tuple(args)
        elif args or action == "set-config":
            raise ValueError("Set both a hotspot name and a password.")
        STATE.mkdir(parents=True, exist_ok=True)
        with (STATE / ".hotspot.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            result = run(action, provided, compatible)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired, TypeError, KeyError) as error:
        message = str(error)
        if isinstance(error, subprocess.TimeoutExpired):
            message = "NetworkManager took too long to respond."
        if provided and isinstance(provided[1], str) and provided[1]:
            message = message.replace(provided[1], "••••")
        print(json.dumps({"success": False, "message": message}))
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
