#!/usr/bin/env python3
import sys
import os
import time
import json
import subprocess
import signal
import re
import glob
import shutil
from collections import defaultdict

# -----------------------------------------------------------------------------
# DynamicYou / Iris System Process Manager Engine
# Zero-dependency, pure Linux /proc & procps engine.
# Provides real-time process aggregation, desktop icon resolution,
# subprocess tree extraction, and dual-mode window focusing.
# -----------------------------------------------------------------------------

ICON_MAPPINGS = {
    'zen-bin': ('Zen Browser', 'zen-browser', 'language'),
    'zen': ('Zen Browser', 'zen-browser', 'language'),
    'firefox': ('Firefox', 'firefox', 'language'),
    'chrome': ('Google Chrome', 'google-chrome', 'language'),
    'google-chrome': ('Google Chrome', 'google-chrome', 'language'),
    'chromium': ('Chromium', 'chromium', 'language'),
    'brave': ('Brave Browser', 'brave-browser', 'language'),
    'brave-browser': ('Brave Browser', 'brave-browser', 'language'),
    'opera': ('Opera', 'opera', 'language'),
    'vivaldi': ('Vivaldi', 'vivaldi', 'language'),
    'edge': ('Microsoft Edge', 'microsoft-edge', 'language'),

    'kitty': ('Kitty Terminal', 'kitty', 'terminal'),
    'alacritty': ('Alacritty', 'Alacritty', 'terminal'),
    'foot': ('Foot', 'foot', 'terminal'),
    'wezterm': ('WezTerm', 'org.wezfurlong.wezterm', 'terminal'),
    'ghostty': ('Ghostty', 'com.mitchellh.ghostty', 'terminal'),
    'bash': ('Bash Shell', 'utilities-terminal', 'terminal'),
    'zsh': ('Zsh Shell', 'utilities-terminal', 'terminal'),
    'fish': ('Fish Shell', 'utilities-terminal', 'terminal'),

    'code': ('VS Code', 'com.visualstudio.code', 'code'),
    'vscodium': ('VSCodium', 'vscodium', 'code'),
    'cursor': ('Cursor Editor', 'cursor', 'code'),
    'cursor-bin': ('Cursor Editor', 'cursor', 'code'),
    'nvim': ('Neovim', 'nvim', 'code'),
    'vim': ('Vim', 'vim', 'code'),
    'sublime_text': ('Sublime Text', 'sublime-text', 'code'),
    'zed': ('Zed Editor', 'dev.zed.Zed', 'code'),

    'vesktop': ('Vesktop', 'vesktop', 'forum'),
    'discord': ('Discord', 'discord', 'forum'),
    'webcord': ('WebCord', 'webcord', 'forum'),
    'telegram-desktop': ('Telegram', 'telegram-desktop', 'send'),
    'telegram': ('Telegram', 'telegram-desktop', 'send'),
    'slack': ('Slack', 'slack', 'forum'),
    'signal-desktop': ('Signal', 'signal-desktop', 'forum'),

    'spotify': ('Spotify', 'spotify', 'music_note'),
    'spotify-launcher': ('Spotify', 'spotify', 'music_note'),
    'amberol': ('Amberol', 'io.bassi.Amberol', 'music_note'),
    'rhythmbox': ('Rhythmbox', 'rhythmbox', 'music_note'),
    'mpv': ('MPV Player', 'mpv', 'play_circle'),
    'vlc': ('VLC Media Player', 'vlc', 'play_circle'),
    'obs': ('OBS Studio', 'com.obsproject.Studio', 'videocam'),
    'obs64': ('OBS Studio', 'com.obsproject.Studio', 'videocam'),

    'steam': ('Steam', 'steam', 'sports_esports'),
    'heroic': ('Heroic Games', 'com.heroicgameslauncher.hgl', 'sports_esports'),
    'lutris': ('Lutris', 'net.lutris.Lutris', 'sports_esports'),
    'blender': ('Blender', 'blender', 'view_in_ar'),
    'gimp': ('GIMP', 'gimp', 'palette'),
    'inkscape': ('Inkscape', 'org.inkscape.Inkscape', 'palette'),
    'krita': ('Krita', 'org.kde.krita', 'palette'),

    'et': ('WPS Spreadsheets', 'wps-office-et', 'description'),
    'wps': ('WPS Office', 'wps-office-wps', 'description'),
    'wpp': ('WPS Presentation', 'wps-office-wpp', 'description'),
    'libreoffice': ('LibreOffice', 'libreoffice-startcenter', 'description'),
    'soffice.bin': ('LibreOffice', 'libreoffice-startcenter', 'description'),
    'obsidian': ('Obsidian', 'obsidian', 'edit_note'),
    'notion-app-electron': ('Notion', 'notion-app-electron', 'edit_note'),

    'yazi': ('Yazi', 'utilities-terminal', 'folder'),
    'thunar': ('Thunar', 'org.xfce.thunar', 'folder'),
    'nautilus': ('Files', 'org.gnome.Nautilus', 'folder'),
    'dolphin': ('Dolphin', 'system-file-manager', 'folder'),
    'nemo': ('Nemo', 'nemo', 'folder'),

    'quickshell': ('Quickshell', 'quickshell', 'widgets'),
    'qs': ('Quickshell', 'quickshell', 'widgets'),
    'hyprland': ('Hyprland', 'hyprland', 'desktop_windows'),
    'pipewire': ('PipeWire Audio', 'audio-card', 'volume_up'),
    'wireplumber': ('WirePlumber', 'audio-card', 'volume_up'),
    'pipewire-pulse': ('PipeWire Pulse', 'audio-card', 'volume_up'),
    'networkmanager': ('NetworkManager', 'network-workgroup', 'wifi'),
    'bluetoothd': ('Bluetooth Service', 'bluetooth', 'bluetooth'),
    'systemd': ('systemd', 'system-run', 'settings'),
    'warp-svc': ('Cloudflare WARP', 'network-vpn', 'vpn_key'),
    'hypridle': ('Hypridle', 'preferences-system', 'bedtime'),
    'hyprlock': ('Hyprlock', 'system-lock-screen', 'lock'),
    'skwd-walld': ('Skwd Wallpaper Service', 'preferences-desktop-wallpaper', 'palette'),
    'skwd-wall-still': ('Skwd Wallpaper', 'preferences-desktop-wallpaper', 'palette'),
    'skwd-wall-vk': ('Skwd Video Wallpaper', 'preferences-desktop-wallpaper', 'palette'),
    'swww-daemon': ('Wallpaper Engine', 'preferences-desktop-wallpaper', 'palette'),
    'kdeconnectd': ('KDE Connect', 'kdeconnect', 'phonelink'),
    'wlsunset': ('Blue Light Filter', 'preferences-system', 'nightlight'),
    'hyprsunset': ('Blue Light Filter', 'preferences-system', 'nightlight'),
    'gammastep': ('Blue Light Filter', 'preferences-system', 'nightlight'),
    'hyprpolkitagent': ('Auth Agent', 'system-lock-screen', 'security'),
    'polkit-kde-authentication-agent-1': ('Auth Agent', 'system-lock-screen', 'security'),
    'polkit-gnome-authentication-agent-1': ('Auth Agent', 'system-lock-screen', 'security'),
    'Xwayland': ('XWayland Server', 'xorg-server', 'display_settings'),
    'xwayland': ('XWayland Server', 'xorg-server', 'display_settings'),
    'wl-paste': ('Clipboard Daemon', 'edit-paste', 'content_paste'),
    'cliphist': ('Clipboard History', 'edit-paste', 'history'),
    'cava': ('CAVA Audio Visualizer', 'audio-card', 'equalizer'),
    'python': ('Python', 'python', 'terminal'),
    'python3': ('Python 3', 'python', 'terminal'),
    'slurp': ('Slurp', 'camera-photo', 'crop'),
    'grim': ('Grim Screenshot', 'camera-photo', 'screenshot_monitor'),
    'grimblast': ('Grimblast Screenshot', 'camera-photo', 'screenshot_monitor'),
    'hyprpicker': ('Hyprpicker', 'color-picker', 'colorize'),
    'wf-recorder': ('Screen Recorder', 'camera-video', 'videocam'),
    'isolated web co': ('Web Content', 'zen-browser', 'language'),
    'isolated web content': ('Web Content', 'zen-browser', 'language'),
    'privileged con': ('Privileged Content', 'zen-browser', 'language'),
    'privileged content': ('Privileged Content', 'zen-browser', 'language'),
    'socket process': ('Socket Process', 'zen-browser', 'language'),
    'rdd process': ('Media Decoder', 'zen-browser', 'play_circle')
}

USER_APP_KEYS = {
    'quickshell', 'qs', 'hyprland', 'waybar', 'rofi', 'wofi', 'fuzzel', 'tofi',
    'zen-bin', 'zen', 'firefox', 'chrome', 'google-chrome', 'chromium', 'brave', 'brave-browser', 'opera', 'vivaldi', 'edge',
    'kitty', 'alacritty', 'foot', 'wezterm', 'ghostty',
    'code', 'vscodium', 'cursor', 'cursor-bin', 'nvim', 'vim', 'sublime_text', 'zed',
    'vesktop', 'discord', 'webcord', 'telegram-desktop', 'telegram', 'slack', 'signal-desktop',
    'spotify', 'amberol', 'rhythmbox', 'mpv', 'vlc', 'obs', 'obs64', 'steam', 'heroic', 'lutris',
    'blender', 'gimp', 'inkscape', 'krita', 'obsidian', 'notion-app-electron',
    'libreoffice', 'soffice.bin', 'wps', 'wpp', 'et',
    'thunar', 'nautilus', 'dolphin', 'nemo', 'yazi'
}

def token_matches(name, token):
    if not name or not token:
        return False
    n, t = name.lower(), token.lower()
    if n == t:
        return True
    if len(t) <= 4:
        return bool(re.search(r'(^|[-_.])' + re.escape(t) + r'($|[-_.])', n))
    return t in n

def resolve_app_info(comm, p_class):
    c = (comm or '').lower()
    cl = (p_class or '').lower()

    if cl in ICON_MAPPINGS:
        return ICON_MAPPINGS[cl]
    if c in ICON_MAPPINGS:
        return ICON_MAPPINGS[c]

    for k, v in ICON_MAPPINGS.items():
        if token_matches(cl, k) or token_matches(c, k):
            return v

    disp = p_class.capitalize() if p_class else comm
    icon_name = cl if cl else c
    return disp, icon_name, 'window' if p_class else 'memory'

def clean_child_info(comm, args):
    a = (args or '').strip()
    c = (comm or '').strip().lower()

    if 'zen' in c or 'firefox' in c or 'isolated' in c or 'privileged' in c or 'socket' in c or 'rdd' in c:
        if 'socket' in a or 'socket' in c:
            return 'Network Socket Service', 'wifi'
        if 'rdd' in a or 'rdd' in c:
            return 'Media Decoder (RDD)', 'play_circle'
        if 'tab' in a:
            return 'Web Content Tab', 'tab'
        if 'forkserver' in a:
            return 'Fork Server', 'account_tree'
        if 'gpu' in a:
            return 'GPU Acceleration', 'speed'
        if 'utility' in a:
            return 'Utility Service', 'tune'
        if 'privileged' in a.lower() or 'privileged' in c:
            return 'Privileged Web Content', 'security'
        if 'isolated' in c:
            return 'Isolated Web Content', 'language'
        return 'Web Content Process', 'language'

    if 'spotify' in c:
        if '--type=renderer' in a:
            return 'Spotify UI Renderer', 'brush'
        if '--type=gpu-process' in a:
            return 'GPU Acceleration', 'speed'
        if '--type=utility' in a:
            return 'Audio / Utility Service', 'volume_up'
        if '--type=zygote' in a:
            return 'Zygote Preloader', 'hourglass_empty'
        if 'crashpad' in a:
            return 'Crash Monitor', 'healing'
        return 'Spotify Worker Process', 'music_note'

    if c == 'nvim':
        return 'Neovim Editor', 'code'
    if c == 'vim':
        return 'Vim Editor', 'code'
    if c == 'agy':
        return 'agy (AI Assistant)', 'psychology'
    if c in ['fish', 'bash', 'zsh', 'sh']:
        return f'{c.capitalize()} Shell', 'terminal'
    if c == 'kitten':
        return 'Kitty Helper Service', 'widgets'
    if 'copilot' in a.lower():
        return 'GitHub Copilot LS', 'neurology'
    if c == 'java':
        return 'Java Language Server', 'coffee'
    if c == 'inotifywait':
        return 'File Watcher', 'visibility'
    if 'node' in c:
        return 'Node.js Runtime', 'terminal'
    if 'python' in c:
        return 'Python Script', 'terminal'
    if c == 'slurp':
        return 'Slurp Selection', 'crop'
    if c in ['grim', 'grimblast']:
        return 'Screenshot Utility', 'screenshot_monitor'
    if c == 'bwrap':
        return 'Bubblewrap Sandbox', 'security'

    return comm if comm else 'Subprocess', 'subdirectory_arrow_right'

def get_mem_info():
    mem = {}
    try:
        with open('/proc/meminfo', 'r') as f:
            for line in f:
                parts = line.split(':')
                if len(parts) == 2:
                    k = parts[0].strip()
                    v = parts[1].strip().split()[0]
                    mem[k] = int(v) * 1024
    except Exception:
        pass

    tot = mem.get('MemTotal', 1)
    avail = mem.get('MemAvailable', mem.get('MemFree', 0) + mem.get('Buffers', 0) + mem.get('Cached', 0))
    cached = mem.get('Cached', 0) + mem.get('SReclaimable', 0)
    buffers = mem.get('Buffers', 0)
    free_raw = mem.get('MemFree', 0)
    used = max(0, tot - avail)
    pct = round((used / tot) * 100.0, 1) if tot > 0 else 0.0

    return {
        "mem_total_bytes": tot,
        "mem_used_bytes": used,
        "mem_total_gb": round(tot / (1024**3), 2),
        "mem_used_gb": round(used / (1024**3), 2),
        "mem_available_gb": round(avail / (1024**3), 2),
        "mem_cached_gb": round(cached / (1024**3), 2),
        "mem_buffers_gb": round(buffers / (1024**3), 2),
        "mem_free_gb": round(free_raw / (1024**3), 2),
        "mem_percent": pct
    }

def _read_proc_stat_cores():
    totals = {}
    try:
        with open('/proc/stat', 'r') as f:
            for line in f:
                if line.startswith('cpu') and (len(line) == 3 or line[3] == ' ' or line[3].isdigit()):
                    key = line.split()[0]
                    parts = [int(x) for x in line.split()[1:]]
                    idle = parts[3] + (parts[4] if len(parts) > 4 else 0)
                    total = sum(parts)
                    totals[key] = (idle, total)
                elif not line.startswith('cpu'):
                    break
    except Exception:
        pass
    return totals

def get_cpu_info():
    cpu_pct = 0.0
    per_core = []
    stat_file = '/dev/shm/quickshell_cpu_cores.json'
    try:
        curr = _read_proc_stat_cores()
        prev = {}
        if os.path.exists(stat_file):
            try:
                with open(stat_file, 'r') as sf:
                    prev = json.load(sf)
            except Exception:
                prev = {}

        if not prev or 'cpu' not in prev:
            time.sleep(0.04)
            prev = curr
            curr = _read_proc_stat_cores()

        try:
            with open(stat_file, 'w') as sf:
                json.dump(curr, sf)
        except Exception:
            pass

        if 'cpu' in curr and 'cpu' in prev:
            ci, ct = curr['cpu']
            pi, pt = prev['cpu']
            dt = ct - pt
            di = ci - pi
            if dt > 0 and di >= 0:
                cpu_pct = round((1.0 - (di / dt)) * 100.0, 1)

        core_keys = sorted(
            [k for k in curr.keys() if k != 'cpu' and k[3:].isdigit()],
            key=lambda k: int(k[3:])
        )
        for k in core_keys:
            ci, ct = curr[k]
            pi, pt = prev.get(k, (ci, ct))
            dt = ct - pt
            di = ci - pi
            if dt > 0 and di >= 0:
                per_core.append(round(max(0.0, min(100.0, (1.0 - (di / dt)) * 100.0)), 1))
            else:
                per_core.append(0.0)
    except Exception:
        pass

    loads = ["0.00", "0.00", "0.00"]
    try:
        with open('/proc/loadavg', 'r') as lf:
            loads = lf.read().strip().split()[:3]
    except Exception:
        pass

    return {
        "cpu_total": max(0.0, min(100.0, cpu_pct)),
        "cpu_count": os.cpu_count() or 1,
        "cpu_per_core": per_core,
        "load_1": loads[0] if len(loads) > 0 else "0.00",
        "load_5": loads[1] if len(loads) > 1 else "0.00",
        "load_15": loads[2] if len(loads) > 2 else "0.00"
    }

_STATIC_HW_CACHE = None

def get_static_hardware():
    global _STATIC_HW_CACHE
    if _STATIC_HW_CACHE is not None:
        return _STATIC_HW_CACHE

    cache_file = '/dev/shm/quickshell_sysmon_static.json'
    if os.path.exists(cache_file):
        try:
            with open(cache_file, 'r') as f:
                _STATIC_HW_CACHE = json.load(f)
                if isinstance(_STATIC_HW_CACHE, dict) and 'physical_cores' in _STATIC_HW_CACHE:
                    return _STATIC_HW_CACHE
        except Exception:
            pass

    # 1. Distro & OS (works identically on NixOS and Arch Linux)
    distro = "Linux"
    if os.path.exists('/etc/os-release'):
        try:
            with open('/etc/os-release', 'r') as f:
                for line in f:
                    if line.startswith('PRETTY_NAME='):
                        distro = line.split('=', 1)[1].strip('"\n')
                        break
        except Exception:
            pass

    # 2. Kernel
    kernel = os.uname().release

    # 3. CPU Model, Physical Cores & Max MHz
    cpu_model = "Processor"
    physical_pairs = set()
    curr_phys = "0"
    try:
        with open('/proc/cpuinfo', 'r') as f:
            for line in f:
                if 'model name' in line and cpu_model == "Processor":
                    raw = line.split(':', 1)[1].strip()
                    cpu_model = raw.replace('(R)', '').replace('(TM)', '').replace(' CPU', '').split('@')[0].strip()
                elif line.startswith('physical id'):
                    curr_phys = line.split(':', 1)[1].strip()
                elif line.startswith('core id'):
                    physical_pairs.add((curr_phys, line.split(':', 1)[1].strip()))
    except Exception:
        pass
    physical_cores = len(physical_pairs) if physical_pairs else (os.cpu_count() or 1)

    cpu_max_mhz = 0
    try:
        max_p = '/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq'
        if os.path.exists(max_p):
            with open(max_p, 'r') as f:
                cpu_max_mhz = round(int(f.read().strip()) / 1000.0)
    except Exception:
        pass

    # 4. GPU Name Detection (fast & zero-hang)
    gpu_name = "Graphics"
    # Check nvidia-smi if available
    if shutil.which('nvidia-smi'):
        try:
            nv = subprocess.run(
                ['nvidia-smi', '--query-gpu=name', '--format=csv,noheader'],
                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=0.3
            )
            if nv.returncode == 0 and nv.stdout.strip():
                gpu_name = nv.stdout.strip().splitlines()[0].replace('NVIDIA ', '').replace('GeForce ', '')
        except Exception:
            pass

    # If still generic, check lspci quickly or sysfs
    if gpu_name in ["Graphics", "Intel Graphics", "AMD Radeon"] and shutil.which('lspci'):
        try:
            p = subprocess.run(['lspci'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=0.4)
            found_gpus = []
            for line in p.stdout.splitlines():
                if any(x in line.lower() for x in ['vga compatible', '3d controller']):
                    m = re.findall(r'\[([^\]]+)\]', line)
                    if m and m[-1].lower() != "amd/ati":
                        clean = m[-1].replace('NVIDIA ', '').replace('GeForce ', '')
                        found_gpus.append(clean)
            if found_gpus:
                # Prefer dedicated GPU if present (e.g. RTX), else integrated
                dedicated = [g for g in found_gpus if any(k in g for k in ['RTX', 'GTX', 'Radeon', 'Arc'])]
                gpu_name = dedicated[0] if dedicated else found_gpus[0]
        except Exception:
            pass

    # Fallback to sysfs vendor detection if still generic
    if gpu_name == "Graphics":
        for dev in glob.glob('/sys/bus/pci/devices/*'):
            try:
                with open(os.path.join(dev, 'class'), 'r') as f:
                    cls = f.read().strip()
                if cls.startswith(('0x0300', '0x0301', '0x0302', '0x0380')):
                    with open(os.path.join(dev, 'vendor'), 'r') as f:
                        vend = f.read().strip().lower()
                    if '0x10de' in vend:
                        gpu_name = "NVIDIA Dedicated GPU"
                        break
                    elif '0x1002' in vend:
                        gpu_name = "AMD Radeon"
                        break
                    elif '0x8086' in vend:
                        gpu_name = "Intel Graphics"
            except Exception:
                pass

    # 5. Total Disk Space (Root '/')
    disk_total = 0.0
    try:
        st = os.statvfs('/')
        disk_total = round((st.f_blocks * st.f_frsize) / (1024**3), 1)
    except Exception:
        pass

    # 6. Total Swap Space
    swap_total = 0.0
    try:
        with open('/proc/meminfo', 'r') as f:
            for line in f:
                if line.startswith('SwapTotal:'):
                    swap_total = round((int(line.split()[1]) * 1024) / (1024**3), 1)
                    break
    except Exception:
        pass

    _STATIC_HW_CACHE = {
        "distro": distro,
        "kernel": kernel,
        "cpu_model": cpu_model,
        "physical_cores": physical_cores,
        "cpu_max_mhz": cpu_max_mhz,
        "gpu_name": gpu_name,
        "disk_total_gb": disk_total,
        "swap_total_gb": swap_total
    }

    try:
        with open(cache_file, 'w') as f:
            json.dump(_STATIC_HW_CACHE, f)
    except Exception:
        pass

    return _STATIC_HW_CACHE

def get_hardware_info():
    st_hw = get_static_hardware()
    distro = st_hw.get("distro", "Linux")
    kernel = st_hw.get("kernel", "")
    cpu_model = st_hw.get("cpu_model", "Processor")
    physical_cores = st_hw.get("physical_cores", os.cpu_count() or 1)
    cpu_max_mhz = st_hw.get("cpu_max_mhz", 0)
    gpu_name = st_hw.get("gpu_name", "Graphics")
    disk_total = st_hw.get("disk_total_gb", 0.0)
    swap_total = st_hw.get("swap_total_gb", 0.0)

    # Dynamic Uptime
    uptime_secs = 0
    try:
        with open('/proc/uptime', 'r') as f:
            uptime_secs = float(f.readline().split()[0])
    except Exception:
        pass
    d = int(uptime_secs // 86400)
    h = int((uptime_secs % 86400) // 3600)
    m = int((uptime_secs % 3600) // 60)
    uptime_str = f"{d}d {h}h {m}m" if d > 0 else (f"{h}h {m}m" if h > 0 else f"{m}m")

    # Dynamic CPU Average MHz
    mhz_list = []
    try:
        with open('/proc/cpuinfo', 'r') as f:
            for line in f:
                if line.startswith('cpu MHz'):
                    mhz_list.append(float(line.split(':', 1)[1].strip()))
    except Exception:
        pass
    avg_mhz = round(sum(mhz_list) / len(mhz_list), 0) if mhz_list else 0

    # Dynamic CPU Package Temperature
    cpu_temp = -1
    hwmon_paths = glob.glob('/sys/class/hwmon/hwmon*/temp*_input') + glob.glob('/sys/class/thermal/thermal_zone*/temp')
    for p in hwmon_paths:
        try:
            with open(p, 'r') as f:
                val = float(f.read().strip())
                if val > 1000:
                    val /= 1000.0
                if 10.0 <= val <= 115.0:
                    cpu_temp = round(val, 1)
                    break
        except Exception:
            pass

    # Dynamic Disk Free & Used
    try:
        st = os.statvfs('/')
        disk_free = round((st.f_bavail * st.f_frsize) / (1024**3), 1)
        disk_used = round(max(0.0, disk_total - disk_free), 1)
        disk_pct = round((disk_used / disk_total) * 100, 1) if disk_total > 0 else 0
    except Exception:
        disk_used, disk_free, disk_pct = 0, 0, 0

    # Dynamic Swap Used
    swap_free = 0
    try:
        with open('/proc/meminfo', 'r') as f:
            for line in f:
                if line.startswith('SwapFree:'):
                    swap_free = round((int(line.split()[1]) * 1024) / (1024**3), 1)
                    break
    except Exception:
        pass
    swap_used = round(max(0.0, swap_total - swap_free), 1)
    swap_pct = round((swap_used / swap_total) * 100, 1) if swap_total > 0 else 0

    # Dynamic GPU Usage, Temp, VRAM, Clock & Power
    gpu_usage = 0.0
    gpu_temp = -1
    gpu_vram_used_mb = 0
    gpu_vram_total_mb = 0
    gpu_clock_mhz = 0
    gpu_power_w = -1.0
    gpu_driver = ""
    # Check AMD DRM busy percent
    for p in glob.glob('/sys/class/drm/card*/device/gpu_busy_percent'):
        try:
            with open(p, 'r') as f:
                gpu_usage = float(f.read().strip())
            dev_dir = os.path.dirname(p)
            vu = os.path.join(dev_dir, 'mem_info_vram_used')
            vt = os.path.join(dev_dir, 'mem_info_vram_total')
            if os.path.exists(vu) and os.path.exists(vt):
                with open(vu, 'r') as f:
                    gpu_vram_used_mb = round(int(f.read().strip()) / (1024 * 1024))
                with open(vt, 'r') as f:
                    gpu_vram_total_mb = round(int(f.read().strip()) / (1024 * 1024))
            break
        except Exception:
            pass
    # Check Intel DRM gt frequency activity
    if gpu_usage == 0:
        for p in glob.glob('/sys/class/drm/card*/gt_act_freq_mhz'):
            try:
                with open(p, 'r') as f:
                    act = float(f.read().strip())
                max_p = p.replace('gt_act_freq_mhz', 'gt_max_freq_mhz')
                with open(max_p, 'r') as f:
                    mx = float(f.read().strip())
                if mx > 0:
                    gpu_usage = round((act / mx) * 100, 1)
                    gpu_clock_mhz = round(act)
                    break
            except Exception:
                pass

    # Check NVIDIA usage via nvidia-smi if available
    if shutil.which('nvidia-smi'):
        try:
            nv = subprocess.run(
                ['nvidia-smi', '--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,clocks.gr,power.draw,driver_version', '--format=csv,noheader,nounits'],
                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=0.25
            )
            if nv.returncode == 0 and nv.stdout.strip():
                parts = [x.strip() for x in nv.stdout.strip().splitlines()[0].split(',')]
                if len(parts) >= 2:
                    try: gpu_usage = float(parts[0])
                    except Exception: pass
                    try: gpu_temp = float(parts[1])
                    except Exception: pass
                if len(parts) >= 4:
                    try: gpu_vram_used_mb = round(float(parts[2]))
                    except Exception: pass
                    try: gpu_vram_total_mb = round(float(parts[3]))
                    except Exception: pass
                if len(parts) >= 5:
                    try: gpu_clock_mhz = round(float(parts[4]))
                    except Exception: pass
                if len(parts) >= 6:
                    try: gpu_power_w = round(float(parts[5]), 1)
                    except Exception: pass
                if len(parts) >= 7:
                    gpu_driver = parts[6]
        except Exception:
            pass

    # Active network interface & IPv4
    net_iface = ""
    net_ip = ""
    try:
        ip_res = subprocess.run(['ip', '-4', 'route', 'get', '1.1.1.1'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=0.2)
        if ip_res.returncode == 0:
            tokens = ip_res.stdout.split()
            if 'dev' in tokens:
                idx = tokens.index('dev')
                if idx + 1 < len(tokens): net_iface = tokens[idx + 1]
            if 'src' in tokens:
                idx = tokens.index('src')
                if idx + 1 < len(tokens): net_ip = tokens[idx + 1]
    except Exception:
        pass

    # Dynamic Network Throughput Rate & Cumulative Totals
    rx, tx = 0, 0
    if os.path.exists('/proc/net/dev'):
        try:
            with open('/proc/net/dev', 'r') as f:
                for line in f.readlines()[2:]:
                    parts = line.split()
                    if len(parts) >= 10 and not parts[0].startswith(('lo', 'virbr', 'docker', 'veth', 'br-')):
                        if not net_iface:
                            net_iface = parts[0].rstrip(':')
                        rx += int(parts[1])
                        tx += int(parts[9])
        except Exception:
            pass

    stat_file = '/dev/shm/quickshell_net_stat'
    prev_rx, prev_tx, prev_time = rx, tx, time.time()
    if os.path.exists(stat_file):
        try:
            with open(stat_file, 'r') as f:
                c = f.read().split()
                if len(c) >= 3:
                    prev_rx, prev_tx, prev_time = int(c[0]), int(c[1]), float(c[2])
        except Exception:
            pass

    now = time.time()
    dt = max(0.2, now - prev_time)
    rx_rate = max(0, (rx - prev_rx) / dt)
    tx_rate = max(0, (tx - prev_tx) / dt)
    try:
        with open(stat_file, 'w') as f:
            f.write(f'{rx} {tx} {now}')
    except Exception:
        pass

    # Dynamic Disk I/O Rate
    disk_r_bytes, disk_w_bytes = 0, 0
    try:
        with open('/proc/diskstats', 'r') as f:
            for line in f:
                parts = line.split()
                if len(parts) >= 10:
                    dev = parts[2]
                    if re.match(r'^(nvme\d+n\d+|sd[a-z]+|vd[a-z]+|hd[a-z]+|mmcblk\d+)$', dev):
                        disk_r_bytes += int(parts[5]) * 512
                        disk_w_bytes += int(parts[9]) * 512
    except Exception:
        pass

    dstat_file = '/dev/shm/quickshell_disk_stat'
    prev_dr, prev_dw, prev_dt = disk_r_bytes, disk_w_bytes, now
    if os.path.exists(dstat_file):
        try:
            with open(dstat_file, 'r') as f:
                dc = f.read().split()
                if len(dc) >= 3:
                    prev_dr, prev_dw, prev_dt = int(dc[0]), int(dc[1]), float(dc[2])
        except Exception:
            pass
    ddt = max(0.2, now - prev_dt)
    disk_r_rate = max(0, (disk_r_bytes - prev_dr) / ddt)
    disk_w_rate = max(0, (disk_w_bytes - prev_dw) / ddt)
    try:
        with open(dstat_file, 'w') as f:
            f.write(f'{disk_r_bytes} {disk_w_bytes} {now}')
    except Exception:
        pass

    def fmt_rate(bps):
        if bps >= 1048576:
            return f"{bps / 1048576:.1f} MB/s"
        if bps >= 1024:
            return f"{bps / 1024:.0f} KB/s"
        return f"{bps:.0f} B/s"

    return {
        "distro": distro,
        "kernel": kernel,
        "uptime_str": uptime_str,
        "cpu_model": cpu_model,
        "physical_cores": physical_cores,
        "cpu_max_mhz": cpu_max_mhz,
        "cpu_mhz": avg_mhz,
        "cpu_temp": cpu_temp,
        "disk_total_gb": disk_total,
        "disk_used_gb": disk_used,
        "disk_free_gb": disk_free,
        "disk_percent": disk_pct,
        "disk_read_rate": round(disk_r_rate, 0),
        "disk_write_rate": round(disk_w_rate, 0),
        "disk_read_str": fmt_rate(disk_r_rate),
        "disk_write_str": fmt_rate(disk_w_rate),
        "swap_total_gb": swap_total,
        "swap_used_gb": swap_used,
        "swap_percent": swap_pct,
        "gpu_name": gpu_name,
        "gpu_usage": gpu_usage,
        "gpu_temp": gpu_temp,
        "gpu_vram_used_mb": gpu_vram_used_mb,
        "gpu_vram_total_mb": gpu_vram_total_mb,
        "gpu_clock_mhz": gpu_clock_mhz,
        "gpu_power_w": gpu_power_w,
        "gpu_driver": gpu_driver,
        "net_iface": net_iface,
        "net_ip": net_ip,
        "net_rx_total_mb": round(rx / (1024 * 1024), 1),
        "net_tx_total_mb": round(tx / (1024 * 1024), 1),
        "net_rx_rate": round(rx_rate, 0),
        "net_tx_rate": round(tx_rate, 0),
        "net_rx_str": fmt_rate(rx_rate),
        "net_tx_str": fmt_rate(tx_rate)
    }

def get_hyprland_windows():
    client_pids = {}
    try:
        p = subprocess.run(['hyprctl', 'clients', '-j'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=0.8)
        clients = json.loads(p.stdout.decode('utf-8'))
        for c in clients:
            c_pid = c.get('pid')
            if c_pid:
                ws = c.get('workspace', {})
                ws_name = ws.get('name', str(ws.get('id', '')))
                client_pids[c_pid] = {
                    'class': c.get('class', ''),
                    'title': c.get('title', ''),
                    'initialClass': c.get('initialClass', ''),
                    'address': c.get('address', ''),
                    'workspace': ws_name,
                    'floating': c.get('floating', False),
                    'fullscreen': c.get('fullscreen', 0) > 0
                }
    except Exception:
        pass
    return client_pids

def get_all_pss():
    pss_map = {}
    try:
        for entry in os.scandir('/proc'):
            if entry.is_dir() and entry.name.isdigit():
                try:
                    with open(f'{entry.path}/smaps_rollup', 'r') as f:
                        for line in f:
                            if line.startswith('Pss:'):
                                pss_map[int(entry.name)] = int(line.split()[1])
                                break
                except Exception:
                    pass
    except Exception:
        pass
    return pss_map

def list_processes():
    mem_info = get_mem_info()
    cpu_info = get_cpu_info()
    cpu_count = cpu_info.get("cpu_count") or 1
    client_pids = get_hyprland_windows()
    pss_map = get_all_pss()

    try:
        out = subprocess.check_output(
            ['ps', '-eo', 'pid,ppid,user,%cpu,%mem,rss,nlwp,stat,etime,comm:30,args'],
            stderr=subprocess.DEVNULL,
            timeout=2.0
        ).decode('utf-8', errors='ignore')
        lines = out.strip().split('\n')
    except Exception:
        lines = []

    STATE_LABELS = {
        'R': 'Running',
        'S': 'Sleeping',
        'I': 'Idle',
        'D': 'Disk wait',
        'Z': 'Zombie',
        'T': 'Stopped',
        't': 'Traced'
    }

    procs = {}
    seen_pids = set()
    ps_re = re.compile(r'^\s*(\d+)\s+(\d+)\s+(\S+)\s+([\d.]+)\s+([\d.]+)\s+(\d+)\s+(\d+)\s+(\S+)\s+(\S+)\s+(.*)$')

    for line in lines[1:]:
        m = ps_re.match(line)
        if not m:
            continue
        try:
            pid = int(m.group(1))
            if pid in seen_pids or pid <= 0:
                continue
            seen_pids.add(pid)

            ppid = int(m.group(2))
            user = m.group(3)
            cpu = float(m.group(4))
            mem_pct = float(m.group(5))
            rss_kb = int(m.group(6))
            nlwp = int(m.group(7))
            stat_code = m.group(8)
            etime = m.group(9)
            rest = m.group(10)
            comm = rest[:30].strip() if len(rest) >= 30 else rest.strip()
            args = rest[31:].strip() if len(rest) > 31 else comm

            is_kernel = (ppid == 2 or pid == 2 or comm.startswith('kworker') or comm.startswith('kthread') or (args.startswith('[') and args.endswith(']')))

            # PSS for proportional shared memory, RSS for resident set size matching btop/top
            pss_kb = pss_map.get(pid, rss_kb)
            proc_mem_mb = round(rss_kb / 1024.0, 1)
            proc_mem_pct = round((rss_kb * 1024.0 / mem_info['mem_total_bytes']) * 100.0, 1) if mem_info['mem_total_bytes'] > 0 else 0.0

            procs[pid] = {
                'pid': pid,
                'ppid': ppid,
                'user': user,
                'cpu_raw': cpu,
                'cpu': round(cpu / cpu_count, 1),
                'mem_pct': proc_mem_pct,
                'mem_kb': pss_kb,
                'rss_kb': rss_kb,
                'mem_mb': proc_mem_mb,
                'pss_mb': round(pss_kb / 1024.0, 1),
                'threads': max(1, nlwp),
                'state': STATE_LABELS.get(stat_code[0] if stat_code else 'S', stat_code),
                'uptime': etime,
                'cmd': args[:240],
                'comm': comm,
                'args': args,
                'is_kernel': is_kernel
            }
        except Exception:
            continue

    # Session boundaries: do not cross these when walking ancestry for child processes
    SESSION_BOUNDARIES = {'systemd', 'hyprland', 'init', 'dbus-daemon', 'dbus-broker'}

    # 1. Discover window client apps & traverse their child subprocesses
    window_children = defaultdict(list)
    claimed_by_window = set()

    for w_pid in client_pids:
        claimed_by_window.add(w_pid)
        queue = [w_pid]
        visited = {w_pid}
        while queue:
            curr = queue.pop(0)
            for p, d in procs.items():
                if d['ppid'] == curr and p not in visited:
                    visited.add(p)
                    # Don't swallow another top-level window client
                    if p in client_pids:
                        continue
                    # Skip task_manager.py helper itself
                    if 'task_manager.py' in d['args']:
                        continue
                    queue.append(p)
                    window_children[w_pid].append(d)
                    claimed_by_window.add(p)

    # 2. Also group orphan workers of window apps (e.g. Spotify crashpad or background workers)
    for pid, p in procs.items():
        if p['is_kernel'] or pid in claimed_by_window:
            continue
        c_lower = p['comm'].lower()
        if c_lower == 'spotify':
            for w_pid, w_info in client_pids.items():
                if 'spotify' in w_info.get('class', '').lower():
                    window_children[w_pid].append(p)
                    claimed_by_window.add(pid)
                    break

    # 3. Discover standalone user applications & desktop tools
    standalone_apps = {}
    standalone_children = defaultdict(list)

    for pid, p in procs.items():
        if p['is_kernel'] or pid in claimed_by_window:
            continue
        comm = p['comm']
        if any(token_matches(comm, k) for k in USER_APP_KEYS):
            is_standalone_root = True
            curr = p['ppid']
            visited = {pid}
            while curr in procs and curr not in visited and curr > 1:
                visited.add(curr)
                p_comm = procs[curr]['comm']
                if p_comm in SESSION_BOUNDARIES:
                    break
                if curr in standalone_apps:
                    is_standalone_root = False
                    standalone_children[curr].append(p)
                    break
                curr = procs[curr]['ppid']

            if is_standalone_root:
                standalone_apps[pid] = p

    # Build Grouped APPS List
    apps_list = []

    # 1. Add window applications
    for w_pid, w_info in client_pids.items():
        root_proc = procs.get(w_pid)
        children = window_children.get(w_pid, [])
        comm = root_proc['comm'] if root_proc else w_info.get('class', 'app')
        p_class = w_info.get('class', '')
        disp_name, icon_name, icon_sym = resolve_app_info(comm, p_class)

        all_pids = [w_pid] + [c['pid'] for c in children]
        raw_cpu = (root_proc['cpu_raw'] if root_proc else 0.0) + sum(c['cpu_raw'] for c in children)
        tot_cpu = round(raw_cpu / cpu_count, 1)
        if children:
            tot_mem_kb = (root_proc['mem_kb'] if root_proc else 0) + sum(c['mem_kb'] for c in children)
        else:
            tot_mem_kb = root_proc['rss_kb'] if root_proc else 0
        tot_mb = round(tot_mem_kb / 1024.0, 1)
        tot_pct = round((tot_mem_kb * 1024 / mem_info['mem_total_bytes']) * 100.0, 1) if mem_info['mem_total_bytes'] > 0 else 0.0

        title = w_info.get('title') or (root_proc['args'].split()[0] if root_proc and root_proc['args'] else comm)
        user = root_proc['user'] if root_proc else ''

        clean_children = []
        for c in children:
            c_title, c_icon = clean_child_info(c['comm'], c['args'])
            clean_children.append({
                "pid": c['pid'],
                "name": c['comm'],
                "title": c_title,
                "cmd": c['cmd'],
                "user": c['user'],
                "state": c['state'],
                "threads": c['threads'],
                "uptime": c['uptime'],
                "pss_mb": c['pss_mb'],
                "icon": c_icon,
                "cpu": c['cpu'],
                "cpu_raw": c['cpu_raw'],
                "mem_mb": c['mem_mb'],
                "mem_percent": c['mem_pct']
            })
        clean_children.sort(key=lambda x: (x['cpu_raw'], x['mem_mb']), reverse=True)
        tot_threads = (root_proc['threads'] if root_proc else 1) + sum(c['threads'] for c in children)

        apps_list.append({
            "pid": w_pid,
            "all_pids": all_pids,
            "name": comm,
            "display_name": disp_name,
            "title": title,
            "cmd": root_proc['cmd'] if root_proc else title,
            "class": p_class,
            "category": "app",
            "cpu": tot_cpu,
            "cpu_raw": raw_cpu,
            "mem_bytes": tot_mem_kb * 1024,
            "mem_mb": tot_mb,
            "pss_mb": tot_mb,
            "mem_percent": tot_pct,
            "user": user,
            "state": root_proc['state'] if root_proc else "Running",
            "threads": tot_threads,
            "uptime": root_proc['uptime'] if root_proc else "",
            "status": "running",
            "icon": icon_sym,
            "icon_name": icon_name,
            "is_kernel": False,
            "has_window": bool(w_info.get('address')),
            "workspace": w_info.get('workspace', ''),
            "address": w_info.get('address', ''),
            "proc_count": len(clean_children) + 1,
            "children": clean_children
        })

    # 2. Add standalone user apps & tools
    for s_pid, s_proc in standalone_apps.items():
        children = standalone_children.get(s_pid, [])
        comm = s_proc['comm']
        disp_name, icon_name, icon_sym = resolve_app_info(comm, '')

        all_pids = [s_pid] + [c['pid'] for c in children]
        raw_cpu = s_proc['cpu_raw'] + sum(c['cpu_raw'] for c in children)
        tot_cpu = round(raw_cpu / cpu_count, 1)
        if children:
            tot_mem_kb = s_proc['mem_kb'] + sum(c['mem_kb'] for c in children)
        else:
            tot_mem_kb = s_proc['rss_kb']
        tot_mb = round(tot_mem_kb / 1024.0, 1)
        tot_pct = round((tot_mem_kb * 1024 / mem_info['mem_total_bytes']) * 100.0, 1) if mem_info['mem_total_bytes'] > 0 else 0.0

        title = s_proc['args'].split()[0] if s_proc['args'] else comm

        clean_children = []
        for c in children:
            c_title, c_icon = clean_child_info(c['comm'], c['args'])
            clean_children.append({
                "pid": c['pid'],
                "name": c['comm'],
                "title": c_title,
                "cmd": c['cmd'],
                "user": c['user'],
                "state": c['state'],
                "threads": c['threads'],
                "uptime": c['uptime'],
                "pss_mb": c['pss_mb'],
                "icon": c_icon,
                "cpu": c['cpu'],
                "cpu_raw": c['cpu_raw'],
                "mem_mb": c['mem_mb'],
                "mem_percent": c['mem_pct']
            })
        clean_children.sort(key=lambda x: (x['cpu_raw'], x['mem_mb']), reverse=True)
        tot_threads = s_proc['threads'] + sum(c['threads'] for c in children)

        apps_list.append({
            "pid": s_pid,
            "all_pids": all_pids,
            "name": comm,
            "display_name": disp_name,
            "title": title,
            "cmd": s_proc['cmd'],
            "class": "",
            "category": "app",
            "cpu": tot_cpu,
            "cpu_raw": raw_cpu,
            "mem_bytes": tot_mem_kb * 1024,
            "mem_mb": tot_mb,
            "pss_mb": tot_mb,
            "mem_percent": tot_pct,
            "user": s_proc['user'],
            "state": s_proc['state'],
            "threads": tot_threads,
            "uptime": s_proc['uptime'],
            "status": "running",
            "icon": icon_sym,
            "icon_name": icon_name,
            "is_kernel": False,
            "has_window": False,
            "workspace": "",
            "address": "",
            "proc_count": len(clean_children) + 1,
            "children": clean_children
        })

    apps_list.sort(key=lambda x: (x['cpu_raw'], x['mem_mb']), reverse=True)

    # Claimed PIDs across all apps and their children
    app_claimed_pids = set()
    for a in apps_list:
        app_claimed_pids.update(a['all_pids'])

    # Build Grouped BACKGROUND Services List (Windows-style process groups)
    bg_groups = defaultdict(list)
    for pid, p in procs.items():
        if p['is_kernel'] or pid in app_claimed_pids:
            continue
        disp_name, icon_name, icon_sym = resolve_app_info(p['comm'], '')
        bg_groups[(disp_name, icon_name, icon_sym)].append(p)

    bg_list = []
    for (disp_name, icon_name, icon_sym), items in bg_groups.items():
        items.sort(key=lambda x: (x['cpu_raw'], x['mem_mb']), reverse=True)
        lead = items[0]
        if len(items) == 1:
            bg_list.append({
                "pid": lead['pid'],
                "all_pids": [lead['pid']],
                "name": lead['comm'],
                "display_name": disp_name,
                "title": lead['args'].split()[0] if lead['args'] else lead['comm'],
                "cmd": lead['cmd'],
                "class": "",
                "category": "background",
                "cpu": lead['cpu'],
                "cpu_raw": lead['cpu_raw'],
                "mem_bytes": lead['rss_kb'] * 1024,
                "mem_mb": lead['mem_mb'],
                "pss_mb": lead['pss_mb'],
                "mem_percent": lead['mem_pct'],
                "user": lead['user'],
                "state": lead['state'],
                "threads": lead['threads'],
                "uptime": lead['uptime'],
                "status": "running",
                "icon": icon_sym,
                "icon_name": icon_name,
                "is_kernel": False,
                "has_window": False,
                "workspace": "",
                "address": "",
                "proc_count": 1,
                "children": []
            })
        else:
            raw_cpu = sum(x['cpu_raw'] for x in items)
            tot_cpu = round(raw_cpu / cpu_count, 1)
            tot_mem_kb = sum(x['mem_kb'] for x in items)
            tot_mb = round(tot_mem_kb / 1024.0, 1)
            tot_pct = round((tot_mem_kb * 1024 / mem_info['mem_total_bytes']) * 100.0, 1) if mem_info['mem_total_bytes'] > 0 else 0.0
            tot_threads = sum(x['threads'] for x in items)
            clean_children = []
            for x in items:
                clean_children.append({
                    "pid": x['pid'],
                    "name": x['comm'],
                    "title": x['args'].split()[0] if x['args'] else x['comm'],
                    "cmd": x['cmd'],
                    "user": x['user'],
                    "state": x['state'],
                    "threads": x['threads'],
                    "uptime": x['uptime'],
                    "pss_mb": x['pss_mb'],
                    "icon": icon_sym,
                    "cpu": x['cpu'],
                    "cpu_raw": x['cpu_raw'],
                    "mem_mb": x['mem_mb'],
                    "mem_percent": x['mem_pct']
                })
            bg_list.append({
                "pid": lead['pid'],
                "all_pids": [x['pid'] for x in items],
                "name": lead['comm'],
                "display_name": disp_name,
                "title": f"{len(items)} background instances",
                "cmd": lead['cmd'],
                "class": "",
                "category": "background",
                "cpu": tot_cpu,
                "cpu_raw": raw_cpu,
                "mem_bytes": tot_mem_kb * 1024,
                "mem_mb": tot_mb,
                "pss_mb": tot_mb,
                "mem_percent": tot_pct,
                "user": lead['user'],
                "state": lead['state'],
                "threads": tot_threads,
                "uptime": lead['uptime'],
                "status": "running",
                "icon": icon_sym,
                "icon_name": icon_name,
                "is_kernel": False,
                "has_window": False,
                "workspace": "",
                "address": "",
                "proc_count": len(items),
                "children": clean_children
            })
    bg_list.sort(key=lambda x: (x['cpu_raw'], x['mem_mb']), reverse=True)

    # Build ALL Processes List
    all_list = []
    for pid, p in procs.items():
        disp_name, icon_name, icon_sym = resolve_app_info(p['comm'], '')
        is_client = pid in client_pids
        win_info = client_pids.get(pid, {})
        all_list.append({
            "pid": pid,
            "all_pids": [pid],
            "name": p['comm'],
            "display_name": disp_name,
            "title": win_info.get('title') if win_info.get('title') else (p['args'].split()[0] if p['args'] else p['comm']),
            "cmd": p['cmd'],
            "class": win_info.get('class', ''),
            "category": "app" if is_client else "background",
            "cpu": p['cpu'],
            "cpu_raw": p['cpu_raw'],
            "mem_bytes": p['rss_kb'] * 1024,
            "mem_mb": p['mem_mb'],
            "pss_mb": p['pss_mb'],
            "mem_percent": p['mem_pct'],
            "user": p['user'],
            "state": p['state'],
            "threads": p['threads'],
            "uptime": p['uptime'],
            "status": "running",
            "icon": icon_sym,
            "icon_name": icon_name,
            "is_kernel": p['is_kernel'],
            "has_window": is_client,
            "workspace": win_info.get('workspace', ''),
            "address": win_info.get('address', ''),
            "proc_count": 1,
            "children": []
        })
    all_list.sort(key=lambda x: (x['cpu_raw'], x['mem_mb']), reverse=True)

    hw_info = get_hardware_info()
    threads_total = sum(p['threads'] for p in procs.values())

    result = {
        "cpu_total": cpu_info["cpu_total"],
        "cpu_count": cpu_info["cpu_count"],
        "cpu_per_core": cpu_info.get("cpu_per_core", []),
        "physical_cores": hw_info["physical_cores"],
        "cpu_max_mhz": hw_info["cpu_max_mhz"],
        "cpu_mhz": hw_info["cpu_mhz"],
        "cpu_temp": hw_info["cpu_temp"],
        "cpu_model": hw_info["cpu_model"],
        "threads_total": threads_total,
        "load_1": cpu_info["load_1"],
        "load_5": cpu_info["load_5"],
        "load_15": cpu_info["load_15"],
        "mem_total_bytes": mem_info["mem_total_bytes"],
        "mem_used_bytes": mem_info["mem_used_bytes"],
        "mem_total_gb": mem_info["mem_total_gb"],
        "mem_used_gb": mem_info["mem_used_gb"],
        "mem_available_gb": mem_info["mem_available_gb"],
        "mem_cached_gb": mem_info["mem_cached_gb"],
        "mem_buffers_gb": mem_info["mem_buffers_gb"],
        "mem_free_gb": mem_info["mem_free_gb"],
        "mem_percent": mem_info["mem_percent"],
        "swap_total_gb": hw_info["swap_total_gb"],
        "swap_used_gb": hw_info["swap_used_gb"],
        "swap_percent": hw_info["swap_percent"],
        "disk_total_gb": hw_info["disk_total_gb"],
        "disk_used_gb": hw_info["disk_used_gb"],
        "disk_free_gb": hw_info["disk_free_gb"],
        "disk_percent": hw_info["disk_percent"],
        "disk_read_rate": hw_info["disk_read_rate"],
        "disk_write_rate": hw_info["disk_write_rate"],
        "disk_read_str": hw_info["disk_read_str"],
        "disk_write_str": hw_info["disk_write_str"],
        "gpu_name": hw_info["gpu_name"],
        "gpu_usage": hw_info["gpu_usage"],
        "gpu_temp": hw_info["gpu_temp"],
        "gpu_vram_used_mb": hw_info["gpu_vram_used_mb"],
        "gpu_vram_total_mb": hw_info["gpu_vram_total_mb"],
        "gpu_clock_mhz": hw_info["gpu_clock_mhz"],
        "gpu_power_w": hw_info["gpu_power_w"],
        "gpu_driver": hw_info["gpu_driver"],
        "net_iface": hw_info["net_iface"],
        "net_ip": hw_info["net_ip"],
        "net_rx_total_mb": hw_info["net_rx_total_mb"],
        "net_tx_total_mb": hw_info["net_tx_total_mb"],
        "net_rx_rate": hw_info["net_rx_rate"],
        "net_tx_rate": hw_info["net_tx_rate"],
        "net_rx_str": hw_info["net_rx_str"],
        "net_tx_str": hw_info["net_tx_str"],
        "distro": hw_info["distro"],
        "kernel": hw_info["kernel"],
        "uptime_str": hw_info["uptime_str"],
        "tasks_total": len(all_list),
        "tasks_apps": len(apps_list),
        "tasks_bg": len(bg_list),
        "apps": apps_list,
        "background": bg_list,
        "all": all_list,
        "processes": apps_list + bg_list
    }

    print(json.dumps(result))

def kill_process(pid_str, force=False):
    try:
        pid = int(pid_str)
    except ValueError:
        print(json.dumps({"success": False, "error": "Invalid PID"}))
        return

    proc_name = f"PID {pid}"
    try:
        with open(f"/proc/{pid}/comm", "r") as f:
            proc_name = f.read().strip()
    except Exception:
        pass

    sig = signal.SIGKILL if force else signal.SIGTERM

    # 1. Kill primary process
    try:
        os.kill(pid, sig)
    except ProcessLookupError:
        print(json.dumps({"success": True, "pid": pid, "name": proc_name, "note": "Already terminated"}))
        return
    except PermissionError:
        print(json.dumps({"success": False, "error": "Permission denied"}))
        return
    except Exception as e:
        print(json.dumps({"success": False, "error": str(e)}))
        return

    # 2. Also terminate child processes if any
    try:
        out = subprocess.check_output(['pgrep', '-P', str(pid)], stderr=subprocess.DEVNULL, timeout=0.5).decode('utf-8')
        for child_pid in out.strip().split():
            try:
                os.kill(int(child_pid), sig)
            except Exception:
                pass
    except Exception:
        pass

    print(json.dumps({"success": True, "pid": pid, "name": proc_name, "forced": force}))

def focus_window(target):
    if not target:
        print(json.dumps({"success": False, "error": "Missing target"}))
        return

    t = target.strip()
    if t.startswith("pid:"):
        selector = t
        try:
            pid_num = int(t.split(":", 1)[1])
            p = subprocess.run(['hyprctl', 'clients', '-j'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=0.8)
            if p.returncode == 0 and p.stdout.strip():
                clients = json.loads(p.stdout)
                for c in clients:
                    if c.get('pid') == pid_num and c.get('address'):
                        selector = f"address:{c['address']}"
                        break
        except Exception:
            pass
    elif t.startswith("address:"):
        addr = t.split(":", 1)[1]
        selector = f"address:{addr if addr.startswith('0x') else '0x' + addr}"
    else:
        selector = f"address:{t if t.startswith('0x') else '0x' + t}"

    # 1. Try hyprlua syntax first (used by this Hyprland setup)
    try:
        lua_expr = f'hl.dsp.focus({{ window = "{selector}" }})'
        res = subprocess.run(
            ['hyprctl', 'dispatch', lua_expr],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=1.0
        )
        if res.returncode == 0 and "ok" in res.stdout.lower():
            print(json.dumps({"success": True, "target": selector, "method": "hyprlua"}))
            return
    except Exception:
        pass

    # 2. Fallback to vanilla Hyprland dispatcher
    try:
        res = subprocess.run(
            ['hyprctl', 'dispatch', 'focuswindow', selector],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=1.0
        )
        if res.returncode == 0 and "ok" in res.stdout.lower():
            print(json.dumps({"success": True, "target": selector, "method": "standard"}))
            return
        print(json.dumps({"success": False, "target": selector, "error": res.stderr.strip() or res.stdout.strip()}))
    except Exception as e:
        print(json.dumps({"success": False, "error": str(e)}))

if __name__ == "__main__":
    if len(sys.argv) > 1:
        cmd = sys.argv[1]
        if cmd == "kill":
            if len(sys.argv) > 2:
                force = len(sys.argv) > 3 and (sys.argv[3] in ["--force", "-9", "force"])
                kill_process(sys.argv[2], force=force)
            else:
                print(json.dumps({"success": False, "error": "Missing PID"}))
        elif cmd == "focus":
            if len(sys.argv) > 2:
                focus_window(sys.argv[2])
            else:
                print(json.dumps({"success": False, "error": "Missing target"}))
        else:
            list_processes()
    else:
        list_processes()
