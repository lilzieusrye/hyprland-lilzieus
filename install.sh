#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    echo "Lỗi: Đừng chạy bằng sudo trực tiếp. Hãy chạy: ./install.sh"
    exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" != "x86_64" ]]; then
    echo "Lỗi: Gói binary này dành cho x86_64 (máy hiện tại: $ARCH)."
    exit 1
fi

if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
    if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "26.04" ]]; then
        echo "Cảnh báo: Gói này đóng cho Ubuntu 26.04 (máy hiện tại: ${PRETTY_NAME:-unknown})."
        read -r -p "Vẫn muốn tiếp tục cài? [y/N] " ans
        [[ "${ans,,}" == "y" ]] || exit 1
    fi
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

echo "==> [1/7] Cài các gói phụ thuộc trên Ubuntu 26.04 (cần sudo)..."
APT_PKGS=(
    patchelf
    xwayland
    xdg-desktop-portal
    xdg-desktop-portal-hyprland
    xdg-desktop-portal-gtk
    hyprpolkitagent
    rofi
    kitty
    gnome-text-editor
    dbus-user-session
    cliphist
    wl-clipboard
    grim
    slurp
    wf-recorder
    ffmpeg
    pulseaudio-utils
    socat
    jq
    curl
    unzip
    python3
    python3-gi
    python3-dbus
    python3-cairo
    python3-gi-cairo
    gir1.2-rsvg-2.0
    libnotify-bin
    brightnessctl
    ddcutil
    playerctl
    pavucontrol
    lm-sensors
    btop
    cava
    cmatrix
    fastfetch
    zsh
    zsh-syntax-highlighting
    starship
    eza
    gammastep
    upower
    power-profiles-daemon
    papirus-icon-theme
    imagemagick
    fcitx5
    fcitx5-bamboo
    fcitx5-unikey
    fcitx5-frontend-gtk3
    fcitx5-frontend-gtk4
    fcitx5-frontend-qt6
    qt6-wayland
    qt6-svg-plugins
    qml6-module-qtquick
    qml6-module-qtquick-controls
    qml6-module-qtquick-dialogs
    qml6-module-qtquick-effects
    qml6-module-qtquick-layouts
    qml6-module-qtquick-shapes
    qml6-module-qtquick-templates
    qml6-module-qtquick-vectorimage
    qml6-module-qtquick-window
    qml6-module-qt5compat-graphicaleffects
    qml6-module-qt-labs-folderlistmodel
    qml6-module-qt-labs-platform
    qml6-module-qt-labs-settings
    qml6-module-qtcore
    qml6-module-qtqml
    qml6-module-qtqml-models
    qml6-module-qtqml-workerscript
    qml6-module-qtwayland-compositor
    libjemalloc2
    libdisplay-info3
    libeis1
    libseat1
    libsdbus-c++2
    libtomlplusplus3t64
    liblua5.5-0
    libmuparser2v5
    libhyprlang2
    libhyprutils10
    libmpv2
    libxcb-errors0
    libxcb-icccm4
    libxcb-composite0
    libxcb-res0
    libxcb-xfixes0
    libxcb-render0
    libxcb-shape0
    libxcb-shm0
    libxcb-dri3-0
    libinput10
    libgbm1
    libgles2
    libegl1
    libwayland-server0
    libwayland-client0
    libwayland-cursor0
    libwayland-egl1
    libxkbcommon0
    libpixman-1-0
    libcairo2
    libpango-1.0-0
    libpangocairo-1.0-0
    libpipewire-0.3-0t64
    libpolkit-agent-1-0
    libpolkit-gobject-1-0
    libpam0g
    libxcursor1
    libzip5
    libmagic1t64
    libarchive13t64
    libiniparser4
    libglvnd0
    libopengl0
    libvulkan1
    libqt6core6t64
    libqt6dbus6
    libqt6gui6
    libqt6network6
    libqt6opengl6
    libqt6qml6
    libqt6qmlmeta6
    libqt6qmlmodels6
    libqt6qmlworkerscript6
    libqt6quick6
    libqt6waylandclient6
    libqt6widgets6
)

sudo apt-get update
sudo apt-get install -y "${APT_PKGS[@]}"
if getent group i2c >/dev/null 2>&1; then
    sudo usermod -aG i2c "$USER" >/dev/null 2>&1 || true
fi
if getent group video >/dev/null 2>&1; then
    sudo usermod -aG video "$USER" >/dev/null 2>&1 || true
fi

echo "==> [2/7] Cài binary Hyprland 0.57.2, Quickshell và công cụ đi kèm..."
mkdir -p "$HOME/.local/bin" "$HOME/.local/opt"
rm -rf "$HOME/.local/opt/hyprland-0.57.2"
cp -a "$SCRIPT_DIR/opt/hyprland-0.57.2" "$HOME/.local/opt/hyprland-0.57.2"

for f in "$HOME/.local/opt/hyprland-0.57.2/bin"/*; do
    if [[ -f "$f" && ! -L "$f" ]] && readelf -h "$f" >/dev/null 2>&1; then
        patchelf --set-rpath '$ORIGIN/../lib' "$f"
    fi
done
for f in "$HOME/.local/opt/hyprland-0.57.2/lib"/*.so*; do
    if [[ -f "$f" && ! -L "$f" ]] && readelf -h "$f" >/dev/null 2>&1; then
        patchelf --set-rpath '$ORIGIN' "$f"
    fi
done

for b in awww awww-daemon hypridle hyprsunset matugen mpvpaper mpvpaper-holder hyprland-0.57.2 cmatrix; do
    if [[ -f "$SCRIPT_DIR/bin/$b" ]]; then
        install -m 0755 "$SCRIPT_DIR/bin/$b" "$HOME/.local/bin/$b"
    fi
done
if [[ -x /usr/bin/brave-browser-stable && -f "$SCRIPT_DIR/bin/brave-browser-stable" ]]; then
    install -m 0755 "$SCRIPT_DIR/bin/brave-browser-stable" "$HOME/.local/bin/brave-browser-stable"
fi
if [[ -f "$HOME/.local/bin/hyprsunset" ]] && readelf -h "$HOME/.local/bin/hyprsunset" >/dev/null 2>&1; then
    patchelf --set-rpath '$ORIGIN/../opt/hyprland-0.57.2/lib' "$HOME/.local/bin/hyprsunset"
fi
sudo install -m 0755 "$SCRIPT_DIR/bin/quickshell" /usr/local/bin/quickshell
sudo ln -sf /usr/local/bin/quickshell /usr/local/bin/qs

echo "==> [3/7] Kiểm tra thư viện động của Hyprland & Quickshell..."
missing_libs=0
for check_bin in "$HOME/.local/opt/hyprland-0.57.2/bin/Hyprland" "$HOME/.local/opt/hyprland-0.57.2/bin/hyprctl" /usr/local/bin/quickshell "$HOME/.local/bin/hypridle" "$HOME/.local/bin/hyprsunset"; do
    [[ -e "$check_bin" ]] || continue
    if ldd "$check_bin" 2>/dev/null | grep -q "not found"; then
        echo "Cảnh báo thiếu thư viện cho $check_bin:"
        ldd "$check_bin" | grep "not found"
        missing_libs=1
    fi
done
if [[ "$missing_libs" -eq 0 ]]; then
    echo "    OK — đủ hết shared libraries!"
fi

echo "==> [4/7] Backup config cũ (nếu có) và cài config Hyprland + Quickshell..."
BACKUP_DIR="$HOME/.config-backup-lilzieus-$(date +%Y%m%d-%H%M%S)"
backed_up=0
mkdir -p "$HOME/.config"
for d in hypr quickshell rofi kitty lilzieus btop cava fastfetch matugen; do
    if [[ -e "$HOME/.config/$d" || -L "$HOME/.config/$d" ]]; then
        mkdir -p "$BACKUP_DIR"
        mv "$HOME/.config/$d" "$BACKUP_DIR/$d"
        backed_up=1
    fi
    if [[ -d "$SCRIPT_DIR/config/$d" ]]; then
        cp -a "$SCRIPT_DIR/config/$d" "$HOME/.config/$d"
    fi
done
for f in brave-flags.conf starship.toml; do
    if [[ -f "$SCRIPT_DIR/config/$f" ]]; then
        if [[ -e "$HOME/.config/$f" || -L "$HOME/.config/$f" ]]; then
            mkdir -p "$BACKUP_DIR"
            mv "$HOME/.config/$f" "$BACKUP_DIR/$f"
            backed_up=1
        fi
        cp -a "$SCRIPT_DIR/config/$f" "$HOME/.config/$f"
    fi
done
if [[ -f "$SCRIPT_DIR/config/zshrc" ]]; then
    if [[ -e "$HOME/.zshrc" || -L "$HOME/.zshrc" ]]; then
        mkdir -p "$BACKUP_DIR"
        mv "$HOME/.zshrc" "$BACKUP_DIR/.zshrc"
        backed_up=1
    fi
    cp -a "$SCRIPT_DIR/config/zshrc" "$HOME/.zshrc"
fi
if [[ "$backed_up" -eq 1 ]]; then
    echo "    Đã backup config cũ vào: $BACKUP_DIR"
fi

chmod +x "$HOME/.config/hypr/scripts/"* 2>/dev/null || true
chmod +x "$HOME/.config/lilzieus/bin/"* 2>/dev/null || true
chmod +x "$HOME/.config/quickshell/hyprquickpaper/"*.sh 2>/dev/null || true
chmod +x "$HOME/.config/quickshell/scripts/"* 2>/dev/null || true

if [[ -d "$SCRIPT_DIR/config/fcitx5" ]]; then
    mkdir -p "$HOME/.config/fcitx5/conf"
    [[ -f "$SCRIPT_DIR/config/fcitx5/config" ]] && cp -a "$SCRIPT_DIR/config/fcitx5/config" "$HOME/.config/fcitx5/config"
    [[ -f "$SCRIPT_DIR/config/fcitx5/profile" ]] && cp -a "$SCRIPT_DIR/config/fcitx5/profile" "$HOME/.config/fcitx5/profile"
    if [[ -d "$SCRIPT_DIR/config/fcitx5/conf" ]]; then
        cp -a "$SCRIPT_DIR/config/fcitx5/conf/." "$HOME/.config/fcitx5/conf/"
    fi
fi

mkdir -p "$HOME/.config/xdg-desktop-portal"
cp -a "$SCRIPT_DIR/config/xdg-desktop-portal/hyprland-portals.conf" "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"

mkdir -p "$HOME/.config/systemd/user"
cp -a "$SCRIPT_DIR/config/systemd/user/hyprpolkitagent.service.d" "$HOME/.config/systemd/user/"
cp -a "$SCRIPT_DIR/config/systemd/user/wallpaper-random.service" "$HOME/.config/systemd/user/"
cp -a "$SCRIPT_DIR/config/systemd/user/wallpaper-random.timer" "$HOME/.config/systemd/user/"

# Auto-detect installed browser for SUPER+B (only pick brave-browser-stable if real binary exists)
detected_browser=""
for cand in /usr/bin/brave-browser-stable brave-browser brave google-chrome chromium chromium-browser firefox; do
    if [[ "$cand" == /* ]]; then
        if [[ -x "$cand" ]]; then
            detected_browser="$(basename "$cand")"
            break
        fi
    elif command -v "$cand" >/dev/null 2>&1; then
        detected_browser="$cand"
        break
    fi
done
if [[ -n "$detected_browser" && "$detected_browser" != "brave-browser-stable" ]]; then
    printf 'browser = "%s"\n' "$detected_browser" > "$HOME/.config/quickshell/state/prefs.lua"
    echo "    Tự nhận trình duyệt mặc định: $detected_browser"
fi

echo "==> [5/7] Cài session GTK/dconf tách riêng khỏi GNOME & con trỏ Lilzieus-Obsidian..."
mkdir -p "$HOME/.local/share/lilzieus-session/config/gtk-3.0" "$HOME/.local/share/lilzieus-session/config/gtk-4.0"
cp -a "$SCRIPT_DIR/session/dconf-profile" "$HOME/.local/share/lilzieus-session/dconf-profile"
cp -a "$SCRIPT_DIR/session/config/gtk-3.0/"* "$HOME/.local/share/lilzieus-session/config/gtk-3.0/"
cp -a "$SCRIPT_DIR/session/config/gtk-4.0/"* "$HOME/.local/share/lilzieus-session/config/gtk-4.0/"
sed -i 's/^gtk-icon-theme-name=.*/gtk-icon-theme-name=Papirus-Dark/' \
    "$HOME/.local/share/lilzieus-session/config/gtk-3.0/settings.ini" \
    "$HOME/.local/share/lilzieus-session/config/gtk-4.0/settings.ini"

# Link non-GTK ~/.config dirs into isolated session config so theme.py can pre-render before first login
for item in "$HOME/.config"/* "$HOME/.config"/.[!.]*; do
    [[ -e "$item" ]] || continue
    name="$(basename "$item")"
    case "$name" in
        gtk-3.0|gtk-4.0) continue ;;
    esac
    if [[ ! -e "$HOME/.local/share/lilzieus-session/config/$name" && ! -L "$HOME/.local/share/lilzieus-session/config/$name" ]]; then
        ln -s "$item" "$HOME/.local/share/lilzieus-session/config/$name"
    fi
done

if [[ -d "$SCRIPT_DIR/icons" ]]; then
    mkdir -p "$HOME/.local/share/icons" "$HOME/.icons/default"
    rm -rf "$HOME/.local/share/icons/Lilzieus-Obsidian"
    cp -a "$SCRIPT_DIR/icons/Lilzieus-Obsidian" "$HOME/.local/share/icons/Lilzieus-Obsidian"
    cp -a "$SCRIPT_DIR/icons/default" "$HOME/.local/share/icons/"
    cp -a "$SCRIPT_DIR/icons/default/index.theme" "$HOME/.icons/default/index.theme"
    ln -sfn "$HOME/.local/share/icons/Lilzieus-Obsidian" "$HOME/.icons/Lilzieus-Obsidian"
fi

echo "==> [6/7] Cài font chữ, hình nền mặc định và trạng thái theme..."
mkdir -p "$HOME/.local/share/fonts" "$HOME/Pictures/Wallpapers" "$HOME/.local/state/lilzieus" "$HOME/.cache/lilzieus"
cp -a "$SCRIPT_DIR/fonts/lilzieus" "$HOME/.local/share/fonts/"
fc-cache -f "$HOME/.local/share/fonts/lilzieus" >/dev/null 2>&1 || true

for w in "$SCRIPT_DIR/wallpapers/"*; do
    base="$(basename "$w")"
    [[ -e "$HOME/Pictures/Wallpapers/$base" ]] || cp -a "$w" "$HOME/Pictures/Wallpapers/$base"
done

DEFAULT_WP="$HOME/Pictures/Wallpapers/23.png"
cat > "$HOME/.local/state/lilzieus/state.json" <<EOF
{
  "mode": "wallpaper",
  "preset": "tokyo-night",
  "mode_appearance": "dark",
  "wallpaper": "$DEFAULT_WP",
  "colorgen": true
}
EOF
printf '%s\n' "$DEFAULT_WP" > "$HOME/.cache/lilzieus/last-wallpaper"
ln -sf "$DEFAULT_WP" "$HOME/.cache/lilzieus/current-still.png"

# Pre-generate initial Matugen/Quickshell palette inside isolated session so first login is styled immediately
if [[ -f "$HOME/.config/lilzieus/bin/theme.py" && -f "$DEFAULT_WP" ]]; then
    python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$DEFAULT_WP" >/dev/null 2>&1 \
        || python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 \
        || true
fi

echo "==> [7/7] Đăng ký session Hyprland vào màn hình đăng nhập GDM..."
tmp_desktop="$(mktemp)"
sed "s|__HOME__|$HOME|g" "$SCRIPT_DIR/wayland-sessions/hyprland-lilzieus.desktop" > "$tmp_desktop"
sudo install -m 0644 "$tmp_desktop" /usr/share/wayland-sessions/hyprland-lilzieus.desktop
rm -f "$tmp_desktop"

systemctl --user daemon-reload >/dev/null 2>&1 || true
systemctl --user enable --now wallpaper-random.timer >/dev/null 2>&1 || true

echo ""
echo "============================================================"
echo "  CÀI ĐẶT HOÀN TẤT!"
echo "  1. Log out khỏi Ubuntu."
echo "  2. Ở màn hình đăng nhập, bấm biểu tượng bánh răng góc dưới"
echo "     bên phải -> chọn 'Hyprland lilzieus (0.57.2)' rồi đăng nhập."
echo ""
echo "  Phím tắt cơ bản:"
echo "    SUPER + T        : Mở terminal (kitty + zsh + starship)"
echo "    SUPER + R        : Bật/ẩn Scratchpad kitty góc phải"
echo "    SUPER + E        : Bật/ẩn Scratchpad Text Editor góc trái"
echo "    SUPER + A        : Mở Quickshell Launcher (Apps / Clipboard / Theme)"
echo "    SUPER + V        : Mở Clipboard History (có preview ảnh)"
echo "    SUPER + G        : Mở Workspace Overview toàn màn hình"
echo "    SUPER + SHIFT + S / ALT + \` : Mở Screenshot (Chụp / Vẽ / Ghim / Quay + GIF)"
echo "    SUPER + B        : Mở trình duyệt"
echo "    SUPER + D        : Mở quản lý file (nautilus)"
echo "    SUPER + Q        : Đóng cửa sổ"
echo "    SUPER + S        : Mở cài đặt giao diện Quickshell"
echo "    SUPER + N        : Mở Side Panel / Dynamic Island & Live Lyrics"
echo "    SUPER + SHIFT + X: Đổi layout Dwindle / Scrolling (SUPER + [ / ] chỉnh cột)"
echo "    SUPER + P        : Chuyển chế độ màn hình (laptop/màn rời)"
echo "    SUPER + L        : Khóa màn hình"
echo "    ALT + Z          : Chuyển gõ tiếng Việt / tiếng Anh (Fcitx5 + Bamboo)"
echo "    SUPER + F1       : Bật/tắt Game Passthrough thuần"
echo "    SUPER + ALT + W  : Đổi hình nền ngẫu nhiên (kèm sẵn 55 ảnh + 19 live MP4)"
echo "============================================================"
