#!/usr/bin/env bash
# Full installation for an already bootable Arch Linux system.
set -euo pipefail
cd -- "$(dirname -- "$(realpath -- "$0")")"
case ${1:-} in
    "") system=true ;;
    --user-only) system=false ;;
    --boot-only) system=boot ;;
    --tuf-light) system=tuf ;;
    *) echo "Использование: ./install.sh [--user-only | --boot-only | --tuf-light]" >&2; exit 2 ;;
esac
if (( EUID == 0 )); then echo "Запусти установку от обычного пользователя с sudo." >&2; exit 1; fi

install_tuf_rule() {
    sudo install -Dm644 arch/70-revelation-tuf.rules /etc/udev/rules.d/70-revelation-tuf.rules
    sudo udevadm control --reload-rules
}

# Existing installations need neither a system upgrade nor a new login.
if [[ $system == tuf ]]; then
    lamp=$(python3 -IB base/scripts/tuf_lamp.py path)
    install_tuf_rule
    sudo udevadm trigger --action=change --settle "/sys/class/hidraw/${lamp##*/}"
    python3 -IB base/scripts/tuf_lamp.py info
    exit 0
fi

# Opt in separately. Never take over the active VT, restart the greeter, or
# make the display manager depend on the success of the splash.
if [[ $system == boot ]]; then
    sudo install -Dm644 base/scripts/ascii-boot.py /usr/local/share/kiroshi/ascii-boot.py
    sudo install -Dm644 systemd/kiroshi-boot@.service /etc/systemd/system/kiroshi-boot@.service
    unit="kiroshi-boot@$(id -u).service"
    config=${XDG_CONFIG_HOME:-$HOME/.config}
    # Quote substitutions for the unit file and store the same settings path
    # even when XDG_CONFIG_HOME is only set in the graphical session.
    python3 - "$config" <<'PY' | sudo install -Dm644 /dev/stdin "/etc/systemd/system/$unit.d/config.conf"
import json, sys
print('[Service]')
print('Environment=' + json.dumps('XDG_CONFIG_HOME=' + sys.argv[1].replace('%', '%%'), ensure_ascii=False))
PY
    sudo systemctl daemon-reload
    sudo systemctl enable "$unit"
    echo "Заставка до входа включена со следующей загрузки. Её можно отключить в Life Vision Revelation Control → ASCII."
    exit 0
fi

if "$system"; then
    [[ -f /etc/arch-release ]] || { echo "Системная установка рассчитана на Arch Linux." >&2; exit 1; }
    packages=(base-devel pacman-contrib python python-pip python-pillow uv json-c libpulse quickshell mangowm
        greetd cage gtk3 qt6-svg qt6-wayland qt6-multimedia kitty ttf-jetbrains-mono-nerd inter-font
        imagemagick swaybg swayidle hyprlock networkmanager bluez bluez-utils polkit-gnome
        pipewire-pulse pipewire-audio wireplumber wl-clipboard wtype wlr-randr grim slurp openrgb libnotify iputils
        tesseract tesseract-data-eng tesseract-data-rus zbar
        playerctl cava brightnessctl sound-theme-freedesktop xdg-utils xdg-desktop-portal-wlr xdg-desktop-portal-gtk
        xorg-xrdb dbus glib2 mesa smartmontools ddcutil)
    if ! (cargo --version && rustc --version) >/dev/null 2>&1; then packages+=(rust); fi
    sudo pacman -Syu --needed "${packages[@]}"
fi

runtime="${XDG_DATA_HOME:-$HOME/.local/share}/kiroshi-arch"
mkdir -p "$runtime/bin"
if ! (command -v wal && python3 -c 'from pywal import colors') >/dev/null 2>&1; then
    python3 -m venv --system-site-packages "$runtime/venv"
    "$runtime/venv/bin/python3" -m pip install 'pywal16==3.8.15'
    ln -sfn "$runtime/venv/bin/wal" "$runtime/bin/wal"
fi
make control-bundle
if [[ -n ${KIROSHI_RESTORE:-} ]]; then python3 -B arch/personal.py restore "$KIROSHI_RESTORE"; fi
python3 -B arch/user-setup.py
target/kiroshi-control.run install
install -m755 target/kiroshi-control.run "$runtime/kiroshi-control.run"
ln -sfn "$runtime/kiroshi-control.run" "$runtime/bin/kiroshi-control"

if "$system"; then
    sudo install -Dm644 arch/70-revelation-vxe.rules /etc/udev/rules.d/70-revelation-vxe.rules
    install_tuf_rule
    sudo install -Dm755 arch/kiroshi-session /usr/local/bin/kiroshi-session
    sudo install -Dm755 arch/kiroshi-mode /usr/local/bin/kiroshi-mode
    sudo install -Dm644 arch/kiroshi.desktop /usr/share/wayland-sessions/kiroshi.desktop
    sudo ./greeter/manage enable
    if [[ -e /sys/class/power_supply/BAT1/charge_control_end_threshold ]]; then
        sudo install -Dm644 systemd/kiroshi-charge-limit.service /etc/systemd/system/kiroshi-charge-limit.service
        sudo systemctl daemon-reload
        sudo systemctl enable --now kiroshi-charge-limit.service
    fi
    sudo systemctl enable NetworkManager.service bluetooth.service
    if [[ -L /etc/systemd/system/display-manager.service && $(basename "$(readlink -f /etc/systemd/system/display-manager.service)") != greetd.service ]]; then
        echo "Сеанс Revelation установлен. На экране входа выбери Revelation."
    else
        sudo systemctl enable greetd.service
        sudo systemctl set-default graphical.target
        echo "Готово. После перезагрузки выбери Revelation на экране входа."
    fi
else
    echo "Установлены пользовательские файлы Revelation."
fi
