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

REPO_SLUG="${LILZIEUS_REPO:-lilzieusrye/hyprland-lilzieus}"
WALLPAPER_REPO_URL="${LILZIEUS_WALLPAPER_REPO:-https://github.com/lilzieusrye/hyprland-lilzieus-wallpapers.git}"
DEFAULT_RELEASE_TAG="v1.1.0"
RELEASE_TAG="${LILZIEUS_RELEASE:-$DEFAULT_RELEASE_TAG}"
BINARY_ARCHIVE="hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz"

BUILD_FROM_SOURCE=0
WALLPAPER_MODE="ask" # ask | yes | no

usage() {
    cat <<'EOF'
Sử dụng: ./install.sh [tùy chọn]

Tùy chọn:
  --build              Tự biên dịch binary từ mã nguồn (scripts/build-binaries.sh) thay vì tải từ GitHub Releases
  --with-wallpapers    Tự động tải trọn bộ hình nền + live MP4 từ repo riêng (không hỏi)
  --skip-wallpapers    Chỉ cài hình nền mặc định (23.png), bỏ qua bộ hình nền mở rộng (~250MB)
  --release <tag>      Chọn tag GitHub Release chứa binary (mặc định: v1.1.0)
  -h, --help           Hiện hướng dẫn này
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build)           BUILD_FROM_SOURCE=1; shift ;;
        --with-wallpapers) WALLPAPER_MODE="yes"; shift ;;
        --skip-wallpapers) WALLPAPER_MODE="no"; shift ;;
        --release)         RELEASE_TAG="${2:?Thiếu tag cho --release}"; shift 2 ;;
        -h|--help)         usage; exit 0 ;;
        *)                 echo "Lỗi: Tham số không hợp lệ: $1"; usage; exit 1 ;;
    esac
done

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
TMP_WORK="$(mktemp -d)"
trap 'rm -rf "$TMP_WORK"' EXIT

MANIFEST_FILE="$HOME/.local/state/lilzieus/install-manifest.env"
STAMP="$(date +%Y%m%d-%H%M%S)"
IS_UPGRADE=0
if [[ -f "$MANIFEST_FILE" ]]; then
    IS_UPGRADE=1
    BACKUP_DIR="$HOME/.local/share/lilzieus-backups/upgrade-$STAMP"
else
    BACKUP_DIR="$HOME/.local/share/lilzieus-backups/pre-install-$STAMP"
fi

BACKUP_ITEMS=()
CREATED_ITEMS=()
backed_up=0

backup_path() {
    # Usage: backup_path <relative-path-under-HOME>
    local rel="$1"
    local abs="$HOME/$rel"
    local dst="$BACKUP_DIR/home/$rel"
    if [[ -e "$abs" || -L "$abs" ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -a "$abs" "$dst"
        BACKUP_ITEMS+=("$rel")
        backed_up=1
    else
        CREATED_ITEMS+=("$rel")
    fi
}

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
    git
    unzip
    zenity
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

echo "==> [2/7] Chuẩn bị và cài binary Hyprland 0.57.2, Quickshell và công cụ đi kèm..."
BIN_SRC_DIR="$SCRIPT_DIR"

if [[ "$BUILD_FROM_SOURCE" -eq 1 ]]; then
    echo "    Đang tự biên dịch binary từ mã nguồn qua scripts/build-binaries.sh..."
    bash "$SCRIPT_DIR/scripts/build-binaries.sh" --out-dir "$TMP_WORK/built"
    tar -xzf "$TMP_WORK/built/$BINARY_ARCHIVE" -C "$TMP_WORK"
    BIN_SRC_DIR="$TMP_WORK"
elif [[ ! -x "$SCRIPT_DIR/opt/hyprland-0.57.2/bin/Hyprland" || ! -x "$SCRIPT_DIR/bin/quickshell" ]]; then
    DL_BASE="https://github.com/${REPO_SLUG}/releases/download/${RELEASE_TAG}"
    echo "    Tải gói binary từ GitHub Releases (${RELEASE_TAG})..."
    curl -fL --retry 3 --progress-bar "$DL_BASE/$BINARY_ARCHIVE" -o "$TMP_WORK/$BINARY_ARCHIVE"

    if [[ "$RELEASE_TAG" == "$DEFAULT_RELEASE_TAG" && -f "$SCRIPT_DIR/SHA256SUMS.txt" ]] && grep -qE "[[:space:]]${BINARY_ARCHIVE}$" "$SCRIPT_DIR/SHA256SUMS.txt"; then
        echo "    Kiểm tra SHA-256 đối chiếu với SHA256SUMS.txt trong repo..."
        grep -E "[[:space:]]${BINARY_ARCHIVE}$" "$SCRIPT_DIR/SHA256SUMS.txt" > "$TMP_WORK/expected.sha256"
    else
        echo "    Tải SHA256SUMS.txt từ GitHub Releases để xác thực..."
        curl -fsSL "$DL_BASE/SHA256SUMS.txt" -o "$TMP_WORK/expected.sha256"
    fi

    if ! (cd "$TMP_WORK" && sha256sum -c expected.sha256); then
        echo "LỖI BẢO MẬT: SHA-256 của $BINARY_ARCHIVE không khớp! Dừng cài đặt."
        exit 1
    fi
    echo "    SHA-256 hợp lệ!"
    tar -xzf "$TMP_WORK/$BINARY_ARCHIVE" -C "$TMP_WORK"
    BIN_SRC_DIR="$TMP_WORK"
fi

mkdir -p "$HOME/.local/bin" "$HOME/.local/opt"
rm -rf "$HOME/.local/opt/hyprland-0.57.2"
cp -a "$BIN_SRC_DIR/opt/hyprland-0.57.2" "$HOME/.local/opt/hyprland-0.57.2"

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

for b in awww awww-daemon hypridle hyprsunset matugen mpvpaper mpvpaper-holder; do
    if [[ -f "$BIN_SRC_DIR/bin/$b" ]]; then
        install -m 0755 "$BIN_SRC_DIR/bin/$b" "$HOME/.local/bin/$b"
    fi
done
for w in hyprland-0.57.2 cmatrix; do
    if [[ -f "$SCRIPT_DIR/bin/$w" ]]; then
        install -m 0755 "$SCRIPT_DIR/bin/$w" "$HOME/.local/bin/$w"
    fi
done
if [[ -x /usr/bin/brave-browser-stable && -f "$SCRIPT_DIR/bin/brave-browser-stable" ]]; then
    install -m 0755 "$SCRIPT_DIR/bin/brave-browser-stable" "$HOME/.local/bin/brave-browser-stable"
fi
if [[ -f "$HOME/.local/bin/hyprsunset" ]] && readelf -h "$HOME/.local/bin/hyprsunset" >/dev/null 2>&1; then
    patchelf --set-rpath '$ORIGIN/../opt/hyprland-0.57.2/lib' "$HOME/.local/bin/hyprsunset"
fi
sudo install -m 0755 "$BIN_SRC_DIR/bin/quickshell" /usr/local/bin/quickshell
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
mkdir -p "$HOME/.config"

for d in hypr quickshell rofi kitty lilzieus btop cava fastfetch matugen; do
    backup_path ".config/$d"
    rm -rf "$HOME/.config/$d"
    if [[ -d "$SCRIPT_DIR/config/$d" ]]; then
        cp -a "$SCRIPT_DIR/config/$d" "$HOME/.config/$d"
    fi
done

for f in brave-flags.conf starship.toml; do
    if [[ -f "$SCRIPT_DIR/config/$f" ]]; then
        backup_path ".config/$f"
        rm -f "$HOME/.config/$f"
        cp -a "$SCRIPT_DIR/config/$f" "$HOME/.config/$f"
    fi
done

if [[ -f "$SCRIPT_DIR/config/zshrc" ]]; then
    backup_path ".zshrc"
    rm -f "$HOME/.zshrc"
    cp -a "$SCRIPT_DIR/config/zshrc" "$HOME/.zshrc"
fi

if [[ -d "$SCRIPT_DIR/config/fcitx5" ]]; then
    backup_path ".config/fcitx5"
    mkdir -p "$HOME/.config/fcitx5/conf"
    [[ -f "$SCRIPT_DIR/config/fcitx5/config" ]] && cp -a "$SCRIPT_DIR/config/fcitx5/config" "$HOME/.config/fcitx5/config"
    [[ -f "$SCRIPT_DIR/config/fcitx5/profile" ]] && cp -a "$SCRIPT_DIR/config/fcitx5/profile" "$HOME/.config/fcitx5/profile"
    if [[ -d "$SCRIPT_DIR/config/fcitx5/conf" ]]; then
        cp -a "$SCRIPT_DIR/config/fcitx5/conf/." "$HOME/.config/fcitx5/conf/"
    fi
fi

backup_path ".config/xdg-desktop-portal/hyprland-portals.conf"
mkdir -p "$HOME/.config/xdg-desktop-portal"
cp -a "$SCRIPT_DIR/config/xdg-desktop-portal/hyprland-portals.conf" "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"

chmod +x "$HOME/.config/hypr/scripts/"* 2>/dev/null || true
chmod +x "$HOME/.config/lilzieus/bin/"* 2>/dev/null || true
chmod +x "$HOME/.config/quickshell/hyprquickpaper/"*.sh 2>/dev/null || true
chmod +x "$HOME/.config/quickshell/scripts/"* 2>/dev/null || true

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
    backup_path ".icons/default/index.theme"
    backup_path ".local/share/icons/default/index.theme"
    mkdir -p "$HOME/.local/share/icons" "$HOME/.icons/default"
    rm -rf "$HOME/.local/share/icons/Lilzieus-Obsidian"
    cp -a "$SCRIPT_DIR/icons/Lilzieus-Obsidian" "$HOME/.local/share/icons/Lilzieus-Obsidian"
    cp -a "$SCRIPT_DIR/icons/default" "$HOME/.local/share/icons/"
    cp -a "$SCRIPT_DIR/icons/default/index.theme" "$HOME/.icons/default/index.theme"
    ln -sfn "$HOME/.local/share/icons/Lilzieus-Obsidian" "$HOME/.icons/Lilzieus-Obsidian"
fi

if [[ "$backed_up" -eq 1 ]]; then
    echo "    Đã backup toàn bộ config cũ vào: $BACKUP_DIR"
fi

# Save install manifest (on upgrade, preserve the ORIGINAL pre-install backup manifest so uninstall still restores pre-Hyprland files)
mkdir -p "$HOME/.local/state/lilzieus"
if [[ "$IS_UPGRADE" -eq 0 ]]; then
    {
        printf 'INSTALLED_BY=%q\n' "hyprland-lilzieus"
        printf 'INSTALLED_AT=%q\n' "$STAMP"
        printf 'BACKUP_DIR=%q\n' "$([[ "$backed_up" -eq 1 ]] && echo "$BACKUP_DIR" || echo "")"
        printf 'BACKUP_ITEMS=('
        for item in "${BACKUP_ITEMS[@]}"; do printf '%q ' "$item"; done
        printf ')\n'
        printf 'CREATED_ITEMS=('
        for item in "${CREATED_ITEMS[@]}"; do printf '%q ' "$item"; done
        printf ')\n'
    } > "$MANIFEST_FILE"
else
    echo "    Giữ nguyên manifest backup gốc từ lần cài đầu để ./uninstall.sh khôi phục đúng trạng thái ban đầu."
fi

echo "==> [6/7] Cài font chữ, hình nền và trạng thái theme..."
mkdir -p "$HOME/.local/share/fonts" "$HOME/Pictures/Wallpapers" "$HOME/.local/state/lilzieus" "$HOME/.cache/lilzieus"
cp -a "$SCRIPT_DIR/fonts/lilzieus" "$HOME/.local/share/fonts/"
fc-cache -f "$HOME/.local/share/fonts/lilzieus" >/dev/null 2>&1 || true

if [[ -d "$SCRIPT_DIR/wallpapers" ]]; then
    for w in "$SCRIPT_DIR/wallpapers/"*; do
        [[ -f "$w" ]] || continue
        base="$(basename "$w")"
        [[ -e "$HOME/Pictures/Wallpapers/$base" ]] || cp -a "$w" "$HOME/Pictures/Wallpapers/$base"
    done
fi

# Offer downloading the full wallpaper pack from the separate wallpaper repo if not already present
wp_count="$(find "$HOME/Pictures/Wallpapers" -maxdepth 1 -type f 2>/dev/null | wc -l)"
want_wp_pack=0
if [[ "$wp_count" -lt 10 ]]; then
    case "$WALLPAPER_MODE" in
        yes) want_wp_pack=1 ;;
        no)  want_wp_pack=0 ;;
        *)
            echo ""
            read -r -p "Tải thêm bộ 74 hình nền (55 ảnh + 19 live MP4, ~250MB) từ repo riêng? [Y/n] " wp_ans
            [[ -z "$wp_ans" || "${wp_ans,,}" == "y" ]] && want_wp_pack=1
            ;;
    esac
fi

if [[ "$want_wp_pack" -eq 1 ]]; then
    echo "    Đang tải bộ hình nền từ $WALLPAPER_REPO_URL..."
    if git clone --depth 1 "$WALLPAPER_REPO_URL" "$TMP_WORK/wallpapers-pack"; then
        for w in "$TMP_WORK/wallpapers-pack/"*; do
            [[ -f "$w" ]] || continue
            base="$(basename "$w")"
            case "${base,,}" in
                readme.md|license*) continue ;;
            esac
            [[ -e "$HOME/Pictures/Wallpapers/$base" ]] || cp -a "$w" "$HOME/Pictures/Wallpapers/$base"
        done
        echo "    Đã cài thêm trọn bộ hình nền vào ~/Pictures/Wallpapers!"
    else
        echo "    Cảnh báo: Không tải được bộ hình nền mở rộng, tiếp tục với hình nền mặc định."
    fi
fi

DEFAULT_WP="$HOME/Pictures/Wallpapers/23.png"
if [[ ! -f "$DEFAULT_WP" ]]; then
    DEFAULT_WP="$(find "$HOME/Pictures/Wallpapers" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.webp' \) | head -n1 || true)"
fi
cat > "$HOME/.local/state/lilzieus/state.json" <<EOF
{
  "mode": "wallpaper",
  "preset": "tokyo-night",
  "mode_appearance": "dark",
  "wallpaper": "$DEFAULT_WP",
  "colorgen": true
}
EOF
if [[ -n "$DEFAULT_WP" && -f "$DEFAULT_WP" ]]; then
    printf '%s\n' "$DEFAULT_WP" > "$HOME/.cache/lilzieus/last-wallpaper"
    ln -sf "$DEFAULT_WP" "$HOME/.cache/lilzieus/current-still.png"
fi

# Pre-generate initial Matugen/Quickshell palette inside isolated session so first login is styled immediately
if [[ -f "$HOME/.config/lilzieus/bin/theme.py" ]]; then
    if [[ -n "$DEFAULT_WP" && -f "$DEFAULT_WP" ]]; then
        python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$DEFAULT_WP" >/dev/null 2>&1 \
            || python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 \
            || true
    else
        python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 || true
    fi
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
echo "  Lưu ý: Khi chạy ./uninstall.sh, toàn bộ config cũ đã backup"
echo "  (.zshrc, kitty, fcitx5, cursor, ...) sẽ được tự động khôi phục."
echo ""
echo "  Phím tắt cơ bản:"
echo "    SUPER + T        : Mở terminal (kitty + zsh + starship)"
echo "    SUPER + R        : Bật/ẩn Scratchpad kitty góc phải"
echo "    SUPER + E        : Bật/ẩn Scratchpad Text Editor góc trái"
echo "    SUPER + A        : Mở Quickshell Launcher (Apps / Clipboard / Theme)"
echo "    SUPER + V        : Mở Clipboard History (có preview ảnh)"
echo "    SUPER + G        : Mở Workspace Overview toàn màn hình"
echo "    SUPER + SHIFT + S / ALT + \` : Screenshot Suite / Chụp toàn màn"
echo "    SUPER + B        : Mở trình duyệt"
echo "    SUPER + D        : Mở quản lý file (nautilus)"
echo "    SUPER + Q        : Đóng cửa sổ"
echo "    SUPER + S        : Mở cài đặt Quickshell (gồm cả mục WALLS & Privacy)"
echo "    SUPER + N        : Mở Dynamic Island (Lịch · Thời tiết · Thông báo · Lyrics)"
echo "    SUPER + W        : Mở Wallpaper Picker (SUPER + ALT + W đổi ngẫu nhiên)"
echo "    SUPER + .        : Chuyển nhanh Dark / Light mode"
echo "    SUPER + SHIFT + L: Đổi layout cửa sổ Dwindle / Scrolling (SUPER + [ / ] chỉnh cột)"
echo "    SUPER + P        : Chuyển chế độ màn hình (laptop/màn rời)"
echo "    SUPER + L        : Khóa màn hình (SUPER + \` mở Power Menu)"
echo "    ALT + Z          : Chuyển gõ tiếng Việt / tiếng Anh (Fcitx5 + Bamboo)"
echo "    SUPER + F1       : Bật/tắt Game Passthrough thuần"
echo "============================================================"
