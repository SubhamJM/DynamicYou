"""Shared desktop inventory. Package names are the installer's Arch requirements.

Route names and shortcut action IDs are joined with their source files at preview
time. Verification commands are data for a future doctor, never run by a preview.
"""

# Only the full desktop owns the session. A shell-only install assumes the host
# provides Hyprland and any existing system services.
SESSION_PACKAGES = """
hyprland hyprlock hypridle hyprlauncher hyprpolkitagent swaybg
xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xorg-xwayland
gnome-keyring kitty yazi fastfetch fish neovim eza git zsh zsh-autosuggestions
zsh-syntax-highlighting direnv zoxide lazygit starship
""".split()

SHELL_PACKAGES = """
hyprpicker hyprsunset xdg-utils fontconfig qt6-base qt6-svg qt6-declarative gcc make binutils pkgconf
pixman libdrm wayland imagemagick wl-clipboard cliphist grim slurp swappy ffmpeg
qt6-5compat qt6-multimedia qt6-multimedia-ffmpeg wf-recorder fd playerctl
brightnessctl pamixer songrec libpulse cava upower networkmanager iw bluez
bluez-utils pipewire pipewire-pulse wireplumber power-profiles-daemon libsecret
dnsmasq iptables curl dbus jq socat libnotify lua python python-dbus python-gobject
kdeconnect python-numpy python-pillow python-pygments python-pyudev python-requests
qrencode 7zip translate-shell tesseract tesseract-data-eng papirus-icon-theme
noto-fonts noto-fonts-emoji ttf-jetbrains-mono-nerd inter-font
""".split()

BROWSERS = {"zen": ("zen-browser", "zen-browser-bin"), "helium": ("helium-browser", "helium-browser-bin")}
SKWD = {"skwd-deck-bin": ("skwd-walld", "skwd-wall-scan", "skwd-helm"),
        "skwd-paper-bin": ("skwd-wall-still", "skwd-wall-vk", "skwd-paper-v2")}

# Source paths are relative to the checkout. Each route in a group inherits
# its runtime, startup owner and settings, plus the base shell requirements.
def feature(packages="", tools="", *, owner="Quickshell",
            settings="quickshell/Prefs.qml", check="qs list", sources=""):
    return dict(packages=packages.split(),
                executables=tools.split(), owner=owner, settings=settings.split(),
                verify=check, sources=sources.split())


FEATURES = {
    "session": feature(packages="hyprland xdg-desktop-portal-hyprland xdg-desktop-portal-gtk",
                       tools="Hyprland start-hyprland hyprctl dbus-update-activation-environment", owner="Hyprland",
                       sources="session/autostart.lua session/startup.py session/runtime-check.qml",
                       settings="hypr/hyprland.lua session/autostart.lua session/startup.py hypr/modules/keybinds.lua",
                       check="Hyprland --verify-config -c hypr/hyprland.lua"),
    "login": feature(packages="sddm", tools="sddm", owner="systemd", settings="session/dynamic-you.desktop",
                     check="systemctl status display-manager.service"),
    "authentication": feature(packages="hyprpolkitagent gnome-keyring libsecret", tools="gnome-keyring-daemon",
                              owner="Hyprland", settings="session/autostart.lua session/startup.py",
                              check="systemctl --user status hyprpolkitagent"),
    "shell": feature("quickshell qt6-declarative python", "qs python3", owner="Hyprland",
                     sources="quickshell/shell.qml quickshell/scripts/launch-quickshell.py quickshell/reload.sh quickshell/surfaces/DesktopDock.qml quickshell/core/features.json"),
    "launcher": feature("fd", "fd", check="fd --version"),
    "shortcuts": feature("lua python", "luac python3",
                         settings="hypr/modules/keybinds.lua", check="luac -p hypr/modules/keybinds.lua"),
    "windows": feature("hyprland", "hyprctl",
                       settings="hypr/modules/windowrules.lua", check="hyprctl monitors"),
    "system": feature("python python-pyudev", "python3", check="python3 --version"),
    "power": feature("power-profiles-daemon upower brightnessctl", "powerprofilesctl upower brightnessctl",
                     check="upower -e", sources="systemd/dynamic-you-battery-limit.service"),
    "network": feature("networkmanager iw dnsmasq iptables", "nmcli iw",
                       check="nmcli general status", sources="quickshell/scripts/vpn_manager.py"),
    "bluetooth": feature("bluez bluez-utils", "bluetoothctl",
                         check="systemctl status bluetooth.service"),
    "devices": feature("kdeconnect qrencode", "kdeconnect-cli qrencode",
                       check="kdeconnect-cli --version"),
    "media": feature("playerctl cava pipewire pipewire-pulse wireplumber pamixer",
                     "playerctl cava wpctl pamixer", check="wpctl status", sources="quickshell/features/music/MediaMiniPlayer.qml"),
    "recognition": feature(packages="songrec", tools="songrec", check="songrec --version"),
    "organizer": feature("python curl", "python3 curl"),
    "notifications": feature("libnotify", "notify-send",
                             check="notify-send --version"),
    "clipboard": feature("wl-clipboard cliphist", "wl-copy wl-paste cliphist",
                         owner="Hyprland watchers + Quickshell", sources="quickshell/scripts/clipboard_manager.py",
                         check="wl-paste --version"),
    "screenshots": feature("grim slurp imagemagick python-pillow", "grim slurp magick",
                           sources="quickshell/modules/ScreenSnip.qml hypr/scripts/screenshot.sh", check="command -v grim"),
    "ruler": feature("quickshell", "qs"),
    "recording": feature("wf-recorder ffmpeg", "wf-recorder ffmpeg", check="ffmpeg -version"),
    "ocr": feature("tesseract tesseract-data-eng python-pillow",
                   "tesseract python3",
                   check="tesseract --list-langs"),
    "translation": feature(packages="translate-shell", tools="trans", check="trans -V"),
    "theme": feature("papirus-icon-theme inter-font python", "python3", sources="quickshell/scripts/theme_palette.py",
                     settings="quickshell/Theme.qml active-theme/material.json hypr/modules/animations.lua"),
    "wallpapers": feature("skwd-deck-bin skwd-paper-bin", " ".join(sum(SKWD.values(), ())),
                          owner="systemd --user + Hyprland", settings="skwd-wall-v2/config.json",
                          check="systemctl --user status skwd-walld.service"),
    "gallery": feature("curl python-requests", "curl python3", check="curl --version"),
    "lock": feature("hypridle hyprlock", "hypridle hyprlock",
                    owner="Hyprland", settings="hypr/scripts/lock-screen.sh", check="command -v hyprlock"),
    "applications": feature(packages="kitty yazi fish zsh neovim starship fastfetch eza", tools="kitty yazi fish zsh nvim starship fastfetch eza",
                            owner="user", settings="kitty yazi fish zsh nvim starship.toml fastfetch eza", check="kitty --version"),
}
