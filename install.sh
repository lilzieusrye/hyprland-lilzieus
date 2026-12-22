#!/usr/bin/env bash
set -Eeuo pipefail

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
SESSION_DIR="${LILZIEUS_SESSION_DIR:-/usr/share/wayland-sessions}"
NO_SUDO="${LILZIEUS_NO_SUDO:-0}"
SKIP_APT="${LILZIEUS_SKIP_APT:-0}"
SKIP_SYSTEMCTL="${LILZIEUS_SKIP_SYSTEMCTL:-0}"

BUILD_FROM_SOURCE=0
WALLPAPER_MODE="ask" # ask | yes | no
DRY_RUN=0
ASSUME_YES=0
KEEP_SHELL=0
NO_VIETNAMESE=0

usage() {
    cat <<'EOF'
Sử dụng: ./install.sh [tùy chọn]

Tùy chọn:
  --dry-run            Xem trước toàn bộ các bước & file sẽ backup/cài (không sửa máy, không gọi sudo)
  -y, --yes            Chạy tự động không hỏi xác nhận (mặc định bỏ qua gói 250MB hình nền trừ khi kèm --with-wallpapers)
  --keep-shell         Giữ nguyên cấu hình shell/CLI hiện có (.zshrc, kitty, starship, btop, cava, fastfetch, brave-flags)
  --no-vietnamese      Bỏ qua bộ gõ tiếng Việt (fcitx5, fcitx5-bamboo, fcitx5-unikey và ~/.config/fcitx5)
  --build              Tự biên dịch binary từ mã nguồn (scripts/build-binaries.sh) thay vì tải từ GitHub Releases
  --with-wallpapers    Tự động tải trọn bộ hình nền + live MP4 từ repo riêng (không hỏi)
  --skip-wallpapers    Chỉ cài hình nền mặc định (23.png), bỏ qua bộ hình nền mở rộng (~250MB)
  --release <tag>      Chọn tag GitHub Release chứa binary (mặc định: v1.1.0)
  -h, --help           Hiện hướng dẫn này
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)         DRY_RUN=1; shift ;;
        -y|--yes)          ASSUME_YES=1; shift ;;
        --keep-shell)      KEEP_SHELL=1; shift ;;
        --no-vietnamese)   NO_VIETNAMESE=1; shift ;;
        --build)           BUILD_FROM_SOURCE=1; shift ;;
        --with-wallpapers) WALLPAPER_MODE="yes"; shift ;;
        --skip-wallpapers) WALLPAPER_MODE="no"; shift ;;
        --release)         RELEASE_TAG="${2:?Thiếu tag cho --release}"; shift 2 ;;
        -h|--help)         usage; exit 0 ;;
        *)                 echo "Lỗi: Tham số không hợp lệ: $1"; usage; exit 1 ;;
    esac
done

if [[ "$ASSUME_YES" -eq 1 && "$WALLPAPER_MODE" == "ask" ]]; then
    WALLPAPER_MODE="no"
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

run_privileged() {
    if [[ "$NO_SUDO" -eq 1 ]]; then
        "$@"
    else
        sudo "$@"
    fi
}

# Build target config lists cleanly based on flags
CORE_CONFIG_DIRS=(hypr quickshell rofi lilzieus matugen)
SHELL_CONFIG_DIRS=(kitty btop cava fastfetch)
SHELL_CONFIG_FILES=(brave-flags.conf starship.toml)
SYSTEMD_USER_ITEMS=(
    .config/systemd/user/hyprpolkitagent.service.d
    .config/systemd/user/wallpaper-random.service
    .config/systemd/user/wallpaper-random.timer
)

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

if [[ "$NO_VIETNAMESE" -eq 0 ]]; then
    APT_PKGS+=(
        fcitx5
        fcitx5-bamboo
        fcitx5-unikey
        fcitx5-frontend-gtk3
        fcitx5-frontend-gtk4
        fcitx5-frontend-qt6
    )
fi

MANIFEST_JSON="$HOME/.local/state/lilzieus/install-manifest.json"
LEGACY_MANIFEST_ENV="$HOME/.local/state/lilzieus/install-manifest.env"
STAMP="$(date +%Y%m%d-%H%M%S)"
IS_UPGRADE=0
if [[ -f "$MANIFEST_JSON" || -f "$LEGACY_MANIFEST_ENV" ]]; then
    IS_UPGRADE=1
    BACKUP_DIR="$HOME/.local/share/lilzieus-backups/upgrade-$STAMP"
else
    BACKUP_DIR="$HOME/.local/share/lilzieus-backups/pre-install-$STAMP"
fi

# Dry-run summary (exits cleanly without touching anything)
if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "=== DRY RUN: Hyprland lilzieus Installer ==="
    echo "Chế độ       : $([[ "$IS_UPGRADE" -eq 1 ]] && echo "Nâng cấp (giữ backup gốc ban đầu)" || echo "Cài mới")"
    echo "Binary source: $([[ "$BUILD_FROM_SOURCE" -eq 1 ]] && echo "Biên dịch từ mã nguồn (scripts/build-binaries.sh)" || echo "GitHub Release $RELEASE_TAG + kiểm tra SHA-256")"
    echo "Keep shell   : $([[ "$KEEP_SHELL" -eq 1 ]] && echo "CÓ (giữ nguyên .zshrc, kitty, starship, btop, cava, fastfetch)" || echo "KHÔNG (cài trọn bộ terminal/shell)")"
    echo "Vietnamese   : $([[ "$NO_VIETNAMESE" -eq 1 ]] && echo "BỎ QUA fcitx5" || echo "Cài fcitx5 + fcitx5-bamboo")"
    echo "Wallpapers   : $WALLPAPER_MODE"
    echo "Backup dir   : $BACKUP_DIR"
    echo ""
    echo "[1/7] APT packages: ${#APT_PKGS[@]} gói ($([[ "$SKIP_APT" -eq 1 ]] && echo "sẽ bỏ qua do LILZIEUS_SKIP_APT=1" || echo "cần sudo apt-get install"))"
    echo "[2/7] User binaries -> $HOME/.local/opt/hyprland-0.57.2 & $HOME/.local/bin/{quickshell,qs,awww,awww-daemon,hypridle,hyprsunset,matugen,mpvpaper,mpvpaper-holder,hyprland-0.57.2,cmatrix}"
    echo "[3/7] Kiểm tra thư viện động (ldd)"
    echo "[4/7] Backup & cài đặt config:"
    for d in "${CORE_CONFIG_DIRS[@]}"; do
        echo "  - ~/.config/$d ($([[ -e "$HOME/.config/$d" || -L "$HOME/.config/$d" ]] && echo "sẽ backup rồi thay" || echo "tạo mới"))"
    done
    if [[ "$KEEP_SHELL" -eq 0 ]]; then
        for d in "${SHELL_CONFIG_DIRS[@]}"; do
            echo "  - ~/.config/$d ($([[ -e "$HOME/.config/$d" || -L "$HOME/.config/$d" ]] && echo "sẽ backup rồi thay" || echo "tạo mới"))"
        done
        for f in "${SHELL_CONFIG_FILES[@]}"; do
            echo "  - ~/.config/$f ($([[ -e "$HOME/.config/$f" || -L "$HOME/.config/$f" ]] && echo "sẽ backup rồi thay" || echo "tạo mới"))"
        done
        echo "  - ~/.zshrc ($([[ -e "$HOME/.zshrc" || -L "$HOME/.zshrc" ]] && echo "sẽ backup rồi thay" || echo "tạo mới"))"
    else
        echo "  - [GIỮ NGUYÊN] ~/.zshrc, ~/.config/{kitty,btop,cava,fastfetch,starship.toml,brave-flags.conf}"
    fi
    if [[ "$NO_VIETNAMESE" -eq 0 ]]; then
        echo "  - ~/.config/fcitx5 ($([[ -e "$HOME/.config/fcitx5" || -L "$HOME/.config/fcitx5" ]] && echo "sẽ backup rồi cập nhật" || echo "tạo mới"))"
    else
        echo "  - [BỎ QUA] ~/.config/fcitx5"
    fi
    echo "  - ~/.config/xdg-desktop-portal/hyprland-portals.conf"
    for su in "${SYSTEMD_USER_ITEMS[@]}"; do
        echo "  - ~/$su ($([[ -e "$HOME/$su" || -L "$HOME/$su" ]] && echo "sẽ backup rồi thay" || echo "tạo mới"))"
    done
    echo "[5/7] Session GTK/dconf cô lập -> ~/.local/share/lilzieus-session & cursor Lilzieus-Obsidian"
    echo "[6/7] Fonts, wallpapers, state.json, manifest JSON -> $MANIFEST_JSON"
    echo "[7/7] GDM entry -> $SESSION_DIR/hyprland-lilzieus.desktop (chỉ file này cần sudo ngoài apt)"
    echo "=== Kết thúc DRY RUN (chưa có file nào bị thay đổi) ==="
    exit 0
fi

if [[ -r /etc/os-release && "${LILZIEUS_SKIP_OS_CHECK:-0}" -eq 0 ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
    if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "26.04" ]]; then
        echo "Cảnh báo: Gói này đóng cho Ubuntu 26.04 (máy hiện tại: ${PRETTY_NAME:-unknown})."
        if [[ "$ASSUME_YES" -eq 0 ]]; then
            read -r -p "Vẫn muốn tiếp tục cài? [y/N] " ans
            [[ "${ans,,}" == "y" ]] || exit 1
        fi
    fi
fi

TMP_WORK="$(mktemp -d)"
ROLLBACK_ARMED=0
BACKUP_ITEMS=()
CREATED_ITEMS=()
backed_up=0
PREV_MANIFEST_SNAPSHOT=""

cleanup() {
    rm -rf "$TMP_WORK"
}

rollback_on_err() {
    local exit_code=$?
    local line_no="${1:-?}"
    if [[ "$ROLLBACK_ARMED" -eq 1 ]]; then
        ROLLBACK_ARMED=0
        echo "" >&2
        echo "LỖI: Cài đặt gặp sự cố tại dòng ${line_no} (exit=${exit_code}). Đang tự động rollback các file đã thay đổi..." >&2
        local rel
        for rel in "${BACKUP_ITEMS[@]}"; do
            [[ -n "$rel" ]] || continue
            if [[ -e "$BACKUP_DIR/home/$rel" || -L "$BACKUP_DIR/home/$rel" ]]; then
                rm -rf "${HOME:?}/$rel"
                mkdir -p "$(dirname "$HOME/$rel")"
                cp -a "$BACKUP_DIR/home/$rel" "$HOME/$rel"
                echo "  [rollback] Khôi phục: ~/$rel" >&2
            fi
        done
        for rel in "${CREATED_ITEMS[@]}"; do
            [[ -n "$rel" ]] || continue
            rm -rf "${HOME:?}/$rel"
            echo "  [rollback] Xóa file tạo dở: ~/$rel" >&2
        done
        if [[ "$IS_UPGRADE" -eq 1 && -n "$PREV_MANIFEST_SNAPSHOT" && -f "$PREV_MANIFEST_SNAPSHOT" ]]; then
            mkdir -p "$(dirname "$MANIFEST_JSON")"
            cp -a "$PREV_MANIFEST_SNAPSHOT" "$MANIFEST_JSON"
        elif [[ "$IS_UPGRADE" -eq 0 ]]; then
            rm -f "$MANIFEST_JSON"
        fi
        echo "Đã rollback xong về trạng thái trước khi chạy install.sh." >&2
    fi
    exit "$exit_code"
}

trap cleanup EXIT
trap 'rollback_on_err $LINENO' ERR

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
if [[ "$SKIP_APT" -eq 1 ]]; then
    echo "    [skip] Bỏ qua apt-get install (LILZIEUS_SKIP_APT=1)."
else
    run_privileged apt-get update
    run_privileged apt-get install -y "${APT_PKGS[@]}"
    if getent group i2c >/dev/null 2>&1; then
        run_privileged usermod -aG i2c "$USER" >/dev/null 2>&1 || true
    fi
    if getent group video >/dev/null 2>&1; then
        run_privileged usermod -aG video "$USER" >/dev/null 2>&1 || true
    fi
fi

echo "==> [2/7] Chuẩn bị và cài binary Hyprland 0.57.2, Quickshell và công cụ đi kèm vào ~/.local..."
BIN_SRC_DIR="$SCRIPT_DIR"

if [[ -n "${LILZIEUS_BIN_ARCHIVE:-}" ]]; then
    echo "    Dùng gói binary cục bộ: $LILZIEUS_BIN_ARCHIVE"
    if [[ -n "${LILZIEUS_BIN_SHA256:-}" ]]; then
        echo "${LILZIEUS_BIN_SHA256}  ${LILZIEUS_BIN_ARCHIVE}" | sha256sum -c -
    fi
    tar -xzf "$LILZIEUS_BIN_ARCHIVE" -C "$TMP_WORK"
    BIN_SRC_DIR="$TMP_WORK"
elif [[ "$BUILD_FROM_SOURCE" -eq 1 ]]; then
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

for b in quickshell awww awww-daemon hypridle hyprsunset matugen mpvpaper mpvpaper-holder; do
    if [[ -f "$BIN_SRC_DIR/bin/$b" ]]; then
        install -m 0755 "$BIN_SRC_DIR/bin/$b" "$HOME/.local/bin/$b"
    fi
done
if [[ -f "$HOME/.local/bin/quickshell" ]]; then
    ln -sf "$HOME/.local/bin/quickshell" "$HOME/.local/bin/qs"
fi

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

echo "==> [3/7] Kiểm tra thư viện động của Hyprland & Quickshell..."
missing_libs=0
for check_bin in "$HOME/.local/opt/hyprland-0.57.2/bin/Hyprland" "$HOME/.local/opt/hyprland-0.57.2/bin/hyprctl" "$HOME/.local/bin/quickshell" "$HOME/.local/bin/hypridle" "$HOME/.local/bin/hyprsunset"; do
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
if [[ -f "$MANIFEST_JSON" ]]; then
    PREV_MANIFEST_SNAPSHOT="$TMP_WORK/prev-manifest.json"
    cp -a "$MANIFEST_JSON" "$PREV_MANIFEST_SNAPSHOT"
fi

# Arm automatic rollback before mutating any user config files
ROLLBACK_ARMED=1
mkdir -p "$HOME/.config"

for d in "${CORE_CONFIG_DIRS[@]}"; do
    backup_path ".config/$d"
    rm -rf "$HOME/.config/$d"
    if [[ -d "$SCRIPT_DIR/config/$d" ]]; then
        cp -a "$SCRIPT_DIR/config/$d" "$HOME/.config/$d"
    fi
done

if [[ "$KEEP_SHELL" -eq 0 ]]; then
    for d in "${SHELL_CONFIG_DIRS[@]}"; do
        backup_path ".config/$d"
        rm -rf "$HOME/.config/$d"
        if [[ -d "$SCRIPT_DIR/config/$d" ]]; then
            cp -a "$SCRIPT_DIR/config/$d" "$HOME/.config/$d"
        fi
    done

    for f in "${SHELL_CONFIG_FILES[@]}"; do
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
else
    echo "    [--keep-shell] Giữ nguyên .zshrc, kitty, btop, cava, fastfetch, starship.toml, brave-flags.conf."
fi

if [[ "$NO_VIETNAMESE" -eq 0 && -d "$SCRIPT_DIR/config/fcitx5" ]]; then
    backup_path ".config/fcitx5"
    mkdir -p "$HOME/.config/fcitx5/conf"
    [[ -f "$SCRIPT_DIR/config/fcitx5/config" ]] && cp -a "$SCRIPT_DIR/config/fcitx5/config" "$HOME/.config/fcitx5/config"
    [[ -f "$SCRIPT_DIR/config/fcitx5/profile" ]] && cp -a "$SCRIPT_DIR/config/fcitx5/profile" "$HOME/.config/fcitx5/profile"
    if [[ -d "$SCRIPT_DIR/config/fcitx5/conf" ]]; then
        cp -a "$SCRIPT_DIR/config/fcitx5/conf/." "$HOME/.config/fcitx5/conf/"
    fi
elif [[ "$NO_VIETNAMESE" -eq 1 ]]; then
    echo "    [--no-vietnamese] Bỏ qua cấu hình fcitx5."
fi

backup_path ".config/xdg-desktop-portal/hyprland-portals.conf"
mkdir -p "$HOME/.config/xdg-desktop-portal"
cp -a "$SCRIPT_DIR/config/xdg-desktop-portal/hyprland-portals.conf" "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"

chmod +x "$HOME/.config/hypr/scripts/"* 2>/dev/null || true
chmod +x "$HOME/.config/lilzieus/bin/"* 2>/dev/null || true
chmod +x "$HOME/.config/quickshell/hyprquickpaper/"*.sh 2>/dev/null || true
chmod +x "$HOME/.config/quickshell/scripts/"* 2>/dev/null || true

mkdir -p "$HOME/.config/systemd/user"
for su in "${SYSTEMD_USER_ITEMS[@]}"; do
    backup_path "$su"
    rm -rf "$HOME/$su"
    src_rel="${su#.config/}"
    if [[ -e "$SCRIPT_DIR/config/$src_rel" ]]; then
        mkdir -p "$(dirname "$HOME/$su")"
        cp -a "$SCRIPT_DIR/config/$src_rel" "$HOME/$su"
    fi
done

# Fault-injection hook for automated rollback tests
if [[ "${LILZIEUS_TEST_FAIL_STEP:-}" == "post_config" ]]; then
    false
fi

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

echo "==> [6/7] Cài font chữ, hình nền, trạng thái theme và ghi manifest JSON..."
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
if [[ -f "$HOME/.config/lilzieus/bin/theme.py" && "${LILZIEUS_SKIP_THEME_APPLY:-0}" -eq 0 ]]; then
    if [[ -n "$DEFAULT_WP" && -f "$DEFAULT_WP" ]]; then
        python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$DEFAULT_WP" >/dev/null 2>&1 \
            || python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 \
            || true
    else
        python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 || true
    fi
fi

# Write pure-data JSON manifest with SHA-256 hashes of all managed files.
# On upgrade, preserve original first-install backup_dir/backup_items/created_items.
MANIFEST_BACKUP_LIST="$TMP_WORK/backup_items.txt"
MANIFEST_CREATED_LIST="$TMP_WORK/created_items.txt"
printf '%s\n' "${BACKUP_ITEMS[@]:-}" > "$MANIFEST_BACKUP_LIST"
printf '%s\n' "${CREATED_ITEMS[@]:-}" > "$MANIFEST_CREATED_LIST"

python3 - "$MANIFEST_JSON" "$LEGACY_MANIFEST_ENV" "$STAMP" "$RELEASE_TAG" \
    "$BACKUP_DIR" "$backed_up" "$KEEP_SHELL" "$NO_VIETNAMESE" \
    "$MANIFEST_BACKUP_LIST" "$MANIFEST_CREATED_LIST" "$SESSION_DIR" <<'PYEOF'
import hashlib, json, os, re, shlex, shutil, sys
from pathlib import Path

manifest_path = Path(sys.argv[1])
legacy_env = Path(sys.argv[2])
stamp = sys.argv[3]
release_tag = sys.argv[4]
cur_backup_dir = sys.argv[5] if sys.argv[6] == "1" else ""
keep_shell = sys.argv[7] == "1"
no_vn = sys.argv[8] == "1"
new_backup_items = [x for x in Path(sys.argv[9]).read_text().splitlines() if x]
new_created_items = [x for x in Path(sys.argv[10]).read_text().splitlines() if x]
session_dir = sys.argv[11]
home = Path(os.environ["HOME"])

def parse_legacy_env(path: Path) -> dict:
    data = {"backup_dir": "", "backup_items": [], "created_items": [], "installed_at": stamp}
    text = path.read_text(errors="replace")
    for key in ("INSTALLED_AT", "BACKUP_DIR"):
        m = re.search(rf"^{key}=(.*)$", text, re.MULTILINE)
        if m:
            toks = shlex.split(m.group(1))
            data[key.lower()] = toks[0] if toks else ""
    for key in ("BACKUP_ITEMS", "CREATED_ITEMS"):
        m = re.search(rf"^{key}=\((.*)\)$", text, re.MULTILINE)
        if m:
            data[key.lower()] = shlex.split(m.group(1))
    return data

prev = None
if manifest_path.is_file():
    try:
        prev = json.loads(manifest_path.read_text())
    except Exception:
        prev = None
elif legacy_env.is_file():
    prev = parse_legacy_env(legacy_env)

if prev:
    installed_at = prev.get("installed_at", stamp)
    orig_backup_dir = prev.get("backup_dir", "")
    orig_backup_items = list(prev.get("backup_items", []))
    orig_created_items = list(prev.get("created_items", []))
    known = set(orig_backup_items) | set(orig_created_items)
    for rel in new_backup_items:
        if rel not in known:
            # Newly managed path that existed prior to this upgrade: copy into orig backup_dir if present
            if orig_backup_dir and cur_backup_dir:
                src = Path(cur_backup_dir) / "home" / rel
                dst = Path(orig_backup_dir) / "home" / rel
                if src.exists() or src.is_symlink():
                    dst.parent.mkdir(parents=True, exist_ok=True)
                    if src.is_dir() and not src.is_symlink():
                        shutil.copytree(src, dst, symlinks=True, dirs_exist_ok=True)
                    else:
                        shutil.copy2(src, dst, follow_symlinks=False)
            elif not orig_backup_dir and cur_backup_dir:
                orig_backup_dir = cur_backup_dir
            orig_backup_items.append(rel)
            known.add(rel)
    for rel in new_created_items:
        if rel not in known:
            orig_created_items.append(rel)
            known.add(rel)
    backup_dir = orig_backup_dir
    backup_items = orig_backup_items
    created_items = orig_created_items
else:
    installed_at = stamp
    backup_dir = cur_backup_dir
    backup_items = new_backup_items
    created_items = new_created_items

# Compute SHA-256 of every installed regular file under managed paths
managed_roots = sorted(set(backup_items + created_items))
installed_hashes = {}

def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

for rel in managed_roots:
    p = home / rel
    if p.is_symlink() or not p.exists():
        continue
    if p.is_file():
        installed_hashes[rel] = sha256_file(p)
    elif p.is_dir():
        for root_dir, dirs, files in os.walk(p):
            dirs[:] = sorted(d for d in dirs if d != "__pycache__")
            for fn in sorted(files):
                fp = Path(root_dir) / fn
                if fp.is_symlink() or not fp.is_file():
                    continue
                r = fp.relative_to(home).as_posix()
                try:
                    installed_hashes[r] = sha256_file(fp)
                except OSError:
                    pass

shared_items = [
    ".config/kitty",
    ".config/btop",
    ".config/cava",
    ".config/fastfetch",
    ".config/starship.toml",
    ".config/brave-flags.conf",
    ".config/fcitx5",
    ".zshrc",
]

manifest = {
    "schema_version": 2,
    "installed_by": "hyprland-lilzieus",
    "release_tag": release_tag,
    "installed_at": installed_at,
    "updated_at": stamp,
    "options": {
        "keep_shell": keep_shell,
        "no_vietnamese": no_vn,
    },
    "backup_dir": backup_dir,
    "backup_items": backup_items,
    "created_items": created_items,
    "shared_items": shared_items,
    "sudo_installed": [f"{session_dir}/hyprland-lilzieus.desktop"],
    "installed_hashes": installed_hashes,
}

manifest_path.parent.mkdir(parents=True, exist_ok=True)
tmp_out = manifest_path.with_suffix(".json.tmp")
tmp_out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
os.replace(tmp_out, manifest_path)
PYEOF

if [[ -f "$LEGACY_MANIFEST_ENV" ]]; then
    rm -f "$LEGACY_MANIFEST_ENV"
fi
if [[ "$IS_UPGRADE" -eq 1 ]]; then
    echo "    Đã cập nhật manifest JSON và giữ nguyên backup gốc ban đầu."
fi

echo "==> [7/7] Đăng ký session Hyprland vào màn hình đăng nhập GDM..."
tmp_desktop="$TMP_WORK/hyprland-lilzieus.desktop"
sed "s|__HOME__|$HOME|g" "$SCRIPT_DIR/wayland-sessions/hyprland-lilzieus.desktop" > "$tmp_desktop"
run_privileged mkdir -p "$SESSION_DIR"
run_privileged install -m 0644 "$tmp_desktop" "$SESSION_DIR/hyprland-lilzieus.desktop"

# Clean stale /usr/local/bin/{quickshell,qs} from older v1.0/v1.1 installs so ~/.local/bin/quickshell takes precedence
if [[ "$NO_SUDO" -eq 0 && ( -e /usr/local/bin/quickshell || -L /usr/local/bin/qs ) ]]; then
    run_privileged rm -f /usr/local/bin/quickshell /usr/local/bin/qs
fi

if [[ "$SKIP_SYSTEMCTL" -eq 0 ]]; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    systemctl --user enable --now wallpaper-random.timer >/dev/null 2>&1 || true
fi

# Installation succeeded — disarm automatic rollback
ROLLBACK_ARMED=0
trap - ERR

if [[ -f "$SCRIPT_DIR/scripts/doctor.sh" ]]; then
    echo ""
    echo "==> Kiểm tra nhanh sau cài đặt (scripts/doctor.sh)..."
    LILZIEUS_SESSION_DIR="$SESSION_DIR" bash "$SCRIPT_DIR/scripts/doctor.sh" --post-install || true
fi

echo ""
echo "============================================================"
echo "  CÀI ĐẶT HOÀN TẤT!"
echo "  1. Log out khỏi Ubuntu."
echo "  2. Ở màn hình đăng nhập, bấm biểu tượng bánh răng góc dưới"
echo "     bên phải -> chọn 'Hyprland lilzieus (0.57.2)' rồi đăng nhập."
echo ""
if [[ "$KEEP_SHELL" -eq 1 ]]; then
    echo "  Lưu ý (--keep-shell): Hãy đảm bảo \$HOME/.local/bin có trong PATH"
    echo "  của shell bạn đang dùng để chạy được 'qs' / 'quickshell' trong terminal."
    echo ""
fi
echo "  Lưu ý: Khi chạy ./uninstall.sh, toàn bộ config cũ đã backup"
echo "  sẽ được tự động khôi phục (có phát hiện file bạn đã tự chỉnh qua SHA-256)."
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
