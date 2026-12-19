#!/usr/bin/env bash
# ==============================================================================
# SDDM Rice Installer (ii-pixel Material You + Niri Wayland Greeter)
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}=== Installing SDDM Rice (ii-pixel Material You) ===${NC}\n"

# Check root privileges
if [ "$EUID" -ne 0 ]; then
    echo -e "${YELLOW}This installer needs root permissions to copy files to /etc and /usr/share.${NC}"
    echo -e "Re-running with sudo..."
    exec sudo bash "$0" "$@"
fi

# 1. Install theme
echo -e "${BLUE}[1/4] Installing theme to /usr/share/sddm/themes/ii-pixel...${NC}"
mkdir -p /usr/share/sddm/themes
rm -rf /usr/share/sddm/themes/ii-pixel
cp -r "${SCRIPT_DIR}/themes/ii-pixel" /usr/share/sddm/themes/
SHARED_ICON_FONT="${SCRIPT_DIR}/../quickshell/assets/fonts/MaterialSymbolsRounded.ttf"
if [ -f "$SHARED_ICON_FONT" ]; then
    mkdir -p /usr/share/sddm/themes/ii-pixel/fonts
    cp -f "$SHARED_ICON_FONT" /usr/share/sddm/themes/ii-pixel/fonts/MaterialSymbolsRounded.ttf
fi
chmod -R 755 /usr/share/sddm/themes/ii-pixel

# 2. Install Niri Wayland greeter compositor configuration (only when niri is installed)
echo -e "${BLUE}[2/4] Configuring SDDM greeter...${NC}"
HAS_NIRI=0
if command -v niri &>/dev/null; then
    HAS_NIRI=1
    mkdir -p /usr/share/inir/sddm
    cp -f "${SCRIPT_DIR}/greeter/niri-greeter.kdl" /usr/share/inir/sddm/niri-greeter.kdl
    chmod 644 /usr/share/inir/sddm/niri-greeter.kdl
else
    echo -e "${YELLOW}niri not found; skipping Wayland greeter override so SDDM uses its default backend.${NC}"
fi

# 3. Install SDDM conf.d drop-ins
echo -e "${BLUE}[3/4] Installing SDDM configurations to /etc/sddm.conf.d/...${NC}"
mkdir -p /etc/sddm.conf.d
for conf in "${SCRIPT_DIR}/conf.d/"*.conf; do
    base="$(basename "$conf")"
    if [ "$base" = "98-inir-greeter.conf" ] && [ "$HAS_NIRI" -ne 1 ]; then
        rm -f "/etc/sddm.conf.d/$base"
        continue
    fi
    cp -f "$conf" "/etc/sddm.conf.d/$base"
    chmod 644 "/etc/sddm.conf.d/$base"
done

if [ -f /etc/sddm.conf ] && grep -Eq '^\s*Current\s*=' /etc/sddm.conf && ! grep -Eq '^\s*Current\s*=\s*ii-pixel\s*$' /etc/sddm.conf; then
    echo -e "${YELLOW}Note: /etc/sddm.conf sets a different [Theme] Current= value, which overrides /etc/sddm.conf.d/. Update or remove it to activate ii-pixel.${NC}"
fi

# Ensure faces directory exists (used by impasto/ii-pixel config)
mkdir -p /var/lib/impasto/faces
chmod 755 /var/lib/impasto/faces

# 4. Enable SDDM service if not enabled
echo -e "${BLUE}[4/4] Verifying SDDM service...${NC}"
if systemctl is-enabled sddm &>/dev/null; then
    echo -e "${GREEN}✓ sddm.service is already enabled.${NC}"
else
    echo -e "${YELLOW}Enabling sddm.service...${NC}"
    systemctl enable sddm
    echo -e "${GREEN}✓ sddm.service enabled.${NC}"
fi

echo -e "\n${GREEN}=== Installation Complete! ===${NC}"
echo -e "You can test the greeter UI without logging out using:"
echo -e "  ${YELLOW}sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/ii-pixel${NC}\n"
