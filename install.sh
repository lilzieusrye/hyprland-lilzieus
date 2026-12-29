#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    echo "Lỗi: Đừng chạy bằng sudo trực tiếp. Hãy chạy: ./install.sh"
    exit 1
fi

CURRENT_USER="${USER:-$(id -un)}"
if [[ -z "${HOME:-}" ]]; then
    HOME="$(getent passwd "$(id -u)" | cut -d: -f6)"
    export HOME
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
KEEP_UPGRADE_BACKUPS="${LILZIEUS_KEEP_UPGRADE_BACKUPS:-5}"

BUILD_FROM_SOURCE=0
WALLPAPER_MODE="ask" # ask | yes | no
DRY_RUN=0
ASSUME_YES=0
KEEP_SHELL=0
NO_VIETNAMESE=0
VERIFY_ATTESTATION="${LILZIEUS_VERIFY_ATTESTATION:-0}"
ALLOW_UNVERIFIED_LOCAL=0

usage() {
    cat <<'EOF'
Sử dụng: ./install.sh [tùy chọn]

Tùy chọn:
  --dry-run                  Xem trước toàn bộ các bước & file sẽ backup/cài (không sửa máy, không gọi sudo)
  -y, --yes                  Chạy tự động không hỏi xác nhận (mặc định bỏ qua gói 250MB hình nền trừ khi kèm --with-wallpapers)
  --keep-shell               Giữ nguyên cấu hình shell/CLI hiện có (.zshrc, kitty, starship, btop, cava, fastfetch, brave-flags)
  --no-vietnamese            Bỏ qua bộ gõ tiếng Việt (fcitx5, fcitx5-bamboo, fcitx5-unikey và ~/.config/fcitx5)
  --build                    Tự biên dịch binary từ mã nguồn (scripts/build-binaries.sh) thay vì tải từ GitHub Releases
  --with-wallpapers          Tự động tải trọn bộ hình nền + live MP4 từ repo riêng (không hỏi)
  --skip-wallpapers          Chỉ cài hình nền mặc định (23.png), bỏ qua bộ hình nền mở rộng (~250MB)
  --release <tag>            Chọn tag GitHub Release chứa binary (mặc định: v1.1.0)
  --verify-attestation       Xác thực thêm SLSA Build Provenance qua `gh attestation verify` khi tải từ GitHub Releases
  --allow-unverified-local   Cho phép dùng binary cục bộ không có SHA256SUMS.txt / BUILD_MANIFEST.json (chỉ dùng khi dev/test)
  -h, --help                 Hiện hướng dẫn này
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)                DRY_RUN=1; shift ;;
        -y|--yes)                 ASSUME_YES=1; shift ;;
        --keep-shell)             KEEP_SHELL=1; shift ;;
        --no-vietnamese)          NO_VIETNAMESE=1; shift ;;
        --build)                  BUILD_FROM_SOURCE=1; shift ;;
        --with-wallpapers)        WALLPAPER_MODE="yes"; shift ;;
        --skip-wallpapers)        WALLPAPER_MODE="no"; shift ;;
        --release)                RELEASE_TAG="${2:?Thiếu tag cho --release}"; shift 2 ;;
        --verify-attestation)     VERIFY_ATTESTATION=1; shift ;;
        --allow-unverified-local) ALLOW_UNVERIFIED_LOCAL=1; shift ;;
        -h|--help)                usage; exit 0 ;;
        *)                        echo "Lỗi: Tham số không hợp lệ: $1"; usage; exit 1 ;;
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
USER_BIN_LIST=(
    quickshell
    qs
    awww
    awww-daemon
    hypridle
    hyprsunset
    matugen
    mpvpaper
    mpvpaper-holder
    hyprland-0.57.2
    cmatrix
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

STATE_DIR="$HOME/.local/state/lilzieus"
MANIFEST_JSON="$STATE_DIR/install-manifest.json"
LEGACY_MANIFEST_ENV="$STATE_DIR/install-manifest.env"
TX_FILE="$STATE_DIR/install-transaction.json"

# Rescue any real (non-symlink, non-GTK) app configs created inside
# ~/.local/share/lilzieus-session/config back into ~/.config before replacing/removing the dir.
preserve_session_app_configs() {
    local archive_root="${1:-}"
    local tag_stamp="${2:-}"
    local session_cfg="$HOME/.local/share/lilzieus-session/config"
    if [[ -z "$tag_stamp" ]]; then
        tag_stamp="$(date +%Y%m%d-%H%M%S)"
    fi
    [[ -d "$session_cfg" ]] || return 0

    local entry name target fallback idx
    mkdir -p "$HOME/.config"
    for entry in "$session_cfg"/* "$session_cfg"/.[!.]* "$session_cfg"/..?*; do
        [[ -e "$entry" || -L "$entry" ]] || continue
        [[ -L "$entry" ]] && continue
        name="$(basename "$entry")"
        case "$name" in
            gtk-3.0|gtk-4.0) continue ;;
        esac

        if [[ -n "$archive_root" ]]; then
            mkdir -p "$archive_root/session-config"
            cp -a "$entry" "$archive_root/session-config/$name"
        fi

        target="$HOME/.config/$name"
        if [[ ! -e "$target" && ! -L "$target" ]]; then
            mv "$entry" "$target"
            echo "    Bảo toàn dữ liệu ứng dụng từ session -> ~/.config/$name"
        else
            fallback="$HOME/.config/${name}.lilzieus-session-${tag_stamp}"
            idx=1
            while [[ -e "$fallback" || -L "$fallback" ]]; do
                fallback="$HOME/.config/${name}.lilzieus-session-${tag_stamp}-${idx}"
                idx=$((idx + 1))
            done
            mv "$entry" "$fallback"
            echo "    Bảo toàn dữ liệu ứng dụng (tránh đè ~/.config/$name) -> ${fallback#"$HOME"/}"
        fi
    done
}

# Idempotent transaction rollback helper — reads TX_FILE + append-only logs on disk so
# it works after ERR, SIGINT, SIGTERM, or even a previous SIGKILL crash.
rollback_transaction_file() {
    local tx_path="$1"
    [[ -f "$tx_path" ]] || return 0

    local tx_status
    tx_status="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$tx_path" 2>/dev/null || true)"
    if [[ "$tx_status" != "installing" && "$tx_status" != "failed" ]]; then
        return 0
    fi

    local tx_bdir tx_is_upgrade tx_prev_manifest
    local home_bak_log home_new_log sudo_bak_log sudo_new_log
    tx_bdir="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("backup_dir",""))' "$tx_path" 2>/dev/null || true)"
    tx_is_upgrade="$(python3 -c 'import json,sys; print("1" if json.load(open(sys.argv[1])).get("is_upgrade") else "0")' "$tx_path" 2>/dev/null || echo "0")"
    tx_prev_manifest="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("prev_manifest_snapshot",""))' "$tx_path" 2>/dev/null || true)"
    home_bak_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("home_backup_log",""))' "$tx_path" 2>/dev/null || true)"
    home_new_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("home_created_log",""))' "$tx_path" 2>/dev/null || true)"
    sudo_bak_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("sudo_backup_log",""))' "$tx_path" 2>/dev/null || true)"
    sudo_new_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("sudo_created_log",""))' "$tx_path" 2>/dev/null || true)"

    if [[ -n "$home_bak_log" && -f "$home_bak_log" ]]; then
        local rel
        while IFS= read -r rel; do
            [[ -n "$rel" ]] || continue
            if [[ -n "$tx_bdir" && ( -e "$tx_bdir/home/$rel" || -L "$tx_bdir/home/$rel" ) ]]; then
                rm -rf "${HOME:?}/$rel"
                mkdir -p "$(dirname "$HOME/$rel")"
                cp -a "$tx_bdir/home/$rel" "$HOME/$rel"
                echo "  [rollback] Khôi phục: ~/$rel" >&2
            fi
        done < <(awk '!seen[$0]++' "$home_bak_log")
    fi

    if [[ -n "$home_new_log" && -f "$home_new_log" ]]; then
        local rel
        while IFS= read -r rel; do
            [[ -n "$rel" ]] || continue
            if [[ "$rel" == ".local/share/lilzieus-session" ]]; then
                preserve_session_app_configs "$tx_bdir" >/dev/null 2>&1 || true
            fi
            if [[ -e "$HOME/$rel" || -L "$HOME/$rel" ]]; then
                rm -rf "${HOME:?}/$rel"
                echo "  [rollback] Xóa mục tạo dở: ~/$rel" >&2
            fi
        done < <(awk '!seen[$0]++' "$home_new_log")
    fi

    if [[ -n "$sudo_bak_log" && -f "$sudo_bak_log" ]]; then
        local abs rel_sys
        while IFS= read -r abs; do
            [[ -n "$abs" ]] || continue
            rel_sys="${abs#/}"
            if [[ -n "$tx_bdir" && ( -e "$tx_bdir/system/$rel_sys" || -L "$tx_bdir/system/$rel_sys" ) ]]; then
                run_privileged mkdir -p "$(dirname "$abs")" >/dev/null 2>&1 || true
                run_privileged cp -a "$tx_bdir/system/$rel_sys" "$abs" >/dev/null 2>&1 || true
                echo "  [rollback] Khôi phục file hệ thống: $abs" >&2
            fi
        done < <(awk '!seen[$0]++' "$sudo_bak_log")
    fi

    if [[ -n "$sudo_new_log" && -f "$sudo_new_log" ]]; then
        local abs
        while IFS= read -r abs; do
            [[ -n "$abs" ]] || continue
            if [[ -e "$abs" || -L "$abs" ]]; then
                run_privileged rm -f "$abs" >/dev/null 2>&1 || true
                echo "  [rollback] Xóa file hệ thống tạo dở: $abs" >&2
            fi
        done < <(awk '!seen[$0]++' "$sudo_new_log")
    fi

    if [[ "$tx_is_upgrade" -eq 1 && -n "$tx_prev_manifest" && -f "$tx_prev_manifest" ]]; then
        mkdir -p "$(dirname "$MANIFEST_JSON")"
        cp -a "$tx_prev_manifest" "$MANIFEST_JSON"
    elif [[ "$tx_is_upgrade" -eq 0 ]]; then
        rm -f "$MANIFEST_JSON"
    fi

    python3 - "$tx_path" <<'PYEOF' 2>/dev/null || true
import json, sys, time
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text())
data["status"] = "rolled_back"
data["rolled_back_at"] = time.strftime("%Y%m%d-%H%M%S")
tmp = p.with_suffix(".json.tmp")
tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
tmp.replace(p)
PYEOF
}

# Detect an interrupted previous transaction (e.g., SIGKILL / power loss) before deciding install vs upgrade
PENDING_TX_STATUS=""
if [[ -f "$TX_FILE" ]]; then
    PENDING_TX_STATUS="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$TX_FILE" 2>/dev/null || true)"
    if [[ "$PENDING_TX_STATUS" == "installing" || "$PENDING_TX_STATUS" == "failed" ]]; then
        if [[ "$DRY_RUN" -eq 1 ]]; then
            echo "Cảnh báo: Phát hiện phiên cài đặt bị gián đoạn trước đó ($TX_FILE, status=$PENDING_TX_STATUS)."
            echo "          Khi chạy thật (không có --dry-run), installer sẽ tự rollback sạch phiên dở đó trước khi cài."
            echo ""
        else
            echo "Phát hiện phiên cài đặt bị gián đoạn trước đó (status=$PENDING_TX_STATUS). Đang tự động rollback trước khi tiếp tục..." >&2
            rollback_transaction_file "$TX_FILE"
        fi
    fi
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
IS_UPGRADE=0
PREV_RELEASE_TAG=""
PREV_SCHEMA_VERSION=0
if [[ -f "$MANIFEST_JSON" ]]; then
    IS_UPGRADE=1
    PREV_RELEASE_TAG="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("release_tag",""))' "$MANIFEST_JSON" 2>/dev/null || true)"
    PREV_SCHEMA_VERSION="$(python3 -c 'import json,sys; print(int(json.load(open(sys.argv[1])).get("schema_version",0)))' "$MANIFEST_JSON" 2>/dev/null || echo "0")"
    BACKUP_DIR="$HOME/.local/share/lilzieus-backups/upgrade-$STAMP"
elif [[ -f "$LEGACY_MANIFEST_ENV" ]]; then
    IS_UPGRADE=1
    PREV_SCHEMA_VERSION=1
    BACKUP_DIR="$HOME/.local/share/lilzieus-backups/upgrade-$STAMP"
else
    BACKUP_DIR="$HOME/.local/share/lilzieus-backups/pre-install-$STAMP"
fi

# Dry-run summary (exits cleanly without touching anything)
if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "=== DRY RUN: Hyprland lilzieus Installer ==="
    echo "Chế độ       : $([[ "$IS_UPGRADE" -eq 1 ]] && echo "Nâng cấp (giữ backup gốc ban đầu + giữ state.json hiện có)" || echo "Cài mới")"
    echo "Binary source: $([[ "$BUILD_FROM_SOURCE" -eq 1 ]] && echo "Biên dịch từ mã nguồn (scripts/build-binaries.sh)" || echo "GitHub Release $RELEASE_TAG + xác thực SHA-256")"
    echo "Keep shell   : $([[ "$KEEP_SHELL" -eq 1 ]] && echo "CÓ (giữ nguyên .zshrc, kitty, starship, btop, cava, fastfetch)" || echo "KHÔNG (cài trọn bộ terminal/shell)")"
    echo "Vietnamese   : $([[ "$NO_VIETNAMESE" -eq 1 ]] && echo "BỎ QUA fcitx5" || echo "Cài fcitx5 + fcitx5-bamboo")"
    echo "Wallpapers   : $WALLPAPER_MODE"
    echo "Backup dir   : $BACKUP_DIR"
    echo "Transaction  : $TX_FILE (bắt ERR/INT/TERM và tự rollback toàn bộ kể cả ~/.local/bin & ~/.local/opt)"
    echo ""
    echo "[1/7] APT packages: ${#APT_PKGS[@]} gói ($([[ "$SKIP_APT" -eq 1 ]] && echo "sẽ bỏ qua do LILZIEUS_SKIP_APT=1" || echo "cần sudo apt-get install; ghi nhận gói mới cài & group i2c/video vào manifest"))"
    echo "[2/7] User binaries (có backup trước khi ghi đè):"
    echo "  - ~/.local/opt/hyprland-0.57.2 ($([[ -e "$HOME/.local/opt/hyprland-0.57.2" || -L "$HOME/.local/opt/hyprland-0.57.2" ]] && echo "sẽ backup rồi thay" || echo "tạo mới"))"
    for b in "${USER_BIN_LIST[@]}"; do
        echo "  - ~/.local/bin/$b ($([[ -e "$HOME/.local/bin/$b" || -L "$HOME/.local/bin/$b" ]] && echo "sẽ backup rồi thay" || echo "tạo mới"))"
    done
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
    echo "[5/7] Session GTK/dconf cô lập -> ~/.local/share/lilzieus-session & cursor Lilzieus-Obsidian (có backup)"
    echo "[6/7] Fonts (~/.local/share/fonts/lilzieus), wallpapers, state.json"
    echo "[7/7] GDM entry -> $SESSION_DIR/hyprland-lilzieus.desktop (có backup nếu đã tồn tại) & ghi manifest JSON v3 -> $MANIFEST_JSON"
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
TX_ACTIVE=0
BACKUP_ITEMS=()
CREATED_ITEMS=()
SUDO_BACKUP_ITEMS=()
SUDO_CREATED_ITEMS=()
declare -A SEEN_HOME_PATHS=()
declare -A SEEN_SUDO_PATHS=()
backed_up=0
PREV_MANIFEST_SNAPSHOT=""
TX_HOME_BAK_LOG="$BACKUP_DIR/tx-home-backup.log"
TX_HOME_NEW_LOG="$BACKUP_DIR/tx-home-created.log"
TX_SUDO_BAK_LOG="$BACKUP_DIR/tx-sudo-backup.log"
TX_SUDO_NEW_LOG="$BACKUP_DIR/tx-sudo-created.log"

APT_ALREADY_PRESENT=()
APT_NEWLY_INSTALLED=()
GROUPS_BEFORE=()
GROUPS_ADDED=()

cleanup() {
    rm -rf "$TMP_WORK"
}

perform_rollback() {
    local reason="$1"
    local exit_code="$2"
    trap - ERR INT TERM
    set +e
    if [[ "$ROLLBACK_ARMED" -eq 1 && "$TX_ACTIVE" -eq 1 ]]; then
        ROLLBACK_ARMED=0
        echo "" >&2
        echo "LỖI/NGẮT ($reason, exit=${exit_code}). Đang tự động rollback toàn bộ thay đổi..." >&2
        python3 - "$TX_FILE" "$reason" <<'PYEOF' 2>/dev/null || true
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
if p.is_file():
    d = json.loads(p.read_text())
    d["status"] = "failed"
    d["failure_reason"] = sys.argv[2]
    tmp = p.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n")
    tmp.replace(p)
PYEOF
        rollback_transaction_file "$TX_FILE"
        echo "Đã rollback xong về trạng thái trước khi chạy install.sh." >&2
    fi
    exit "$exit_code"
}

rollback_on_err() {
    local line_no="${1:-?}"
    local exit_code="${2:-1}"
    perform_rollback "ERR tại dòng ${line_no}" "$exit_code"
}

rollback_on_signal() {
    local sig="$1"
    local exit_code="$2"
    perform_rollback "Tín hiệu SIG${sig}" "$exit_code"
}

trap cleanup EXIT
trap 'rollback_on_err "$LINENO" "$?"' ERR
trap 'rollback_on_signal INT 130' INT
trap 'rollback_on_signal TERM 143' TERM

begin_transaction() {
    mkdir -p "$STATE_DIR" "$BACKUP_DIR"
    : > "$TX_HOME_BAK_LOG"
    : > "$TX_HOME_NEW_LOG"
    : > "$TX_SUDO_BAK_LOG"
    : > "$TX_SUDO_NEW_LOG"

    if [[ -f "$MANIFEST_JSON" ]]; then
        PREV_MANIFEST_SNAPSHOT="$BACKUP_DIR/prev-manifest.json"
        cp -a "$MANIFEST_JSON" "$PREV_MANIFEST_SNAPSHOT"
    fi

    python3 - "$TX_FILE" "$STAMP" "$RELEASE_TAG" "$IS_UPGRADE" "$BACKUP_DIR" \
        "$PREV_MANIFEST_SNAPSHOT" "$TX_HOME_BAK_LOG" "$TX_HOME_NEW_LOG" \
        "$TX_SUDO_BAK_LOG" "$TX_SUDO_NEW_LOG" <<'PYEOF'
import json, sys
from pathlib import Path

tx = {
    "schema_version": 3,
    "status": "installing",
    "started_at": sys.argv[2],
    "release_tag": sys.argv[3],
    "is_upgrade": sys.argv[4] == "1",
    "backup_dir": sys.argv[5],
    "prev_manifest_snapshot": sys.argv[6],
    "home_backup_log": sys.argv[7],
    "home_created_log": sys.argv[8],
    "sudo_backup_log": sys.argv[9],
    "sudo_created_log": sys.argv[10],
}
p = Path(sys.argv[1])
tmp = p.with_suffix(".json.tmp")
tmp.write_text(json.dumps(tx, indent=2, ensure_ascii=False) + "\n")
tmp.replace(p)
PYEOF

    TX_ACTIVE=1
    ROLLBACK_ARMED=1
}

backup_path() {
    # Usage: backup_path <relative-path-under-HOME>
    local rel="$1"
    if [[ -n "${SEEN_HOME_PATHS[$rel]+x}" ]]; then
        return 0
    fi
    SEEN_HOME_PATHS[$rel]=1

    local abs="$HOME/$rel"
    local dst="$BACKUP_DIR/home/$rel"
    if [[ -e "$abs" || -L "$abs" ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -a "$abs" "$dst"
        BACKUP_ITEMS+=("$rel")
        printf '%s\n' "$rel" >> "$TX_HOME_BAK_LOG"
        backed_up=1
    else
        CREATED_ITEMS+=("$rel")
        printf '%s\n' "$rel" >> "$TX_HOME_NEW_LOG"
    fi
}

backup_sudo_path() {
    # Usage: backup_sudo_path <absolute-system-path>
    local abs="$1"
    if [[ -n "${SEEN_SUDO_PATHS[$abs]+x}" ]]; then
        return 0
    fi
    SEEN_SUDO_PATHS[$abs]=1

    local rel_sys="${abs#/}"
    local dst="$BACKUP_DIR/system/$rel_sys"
    if [[ -e "$abs" || -L "$abs" ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -a "$abs" "$dst"
        SUDO_BACKUP_ITEMS+=("$abs")
        printf '%s\n' "$abs" >> "$TX_SUDO_BAK_LOG"
        backed_up=1
    else
        SUDO_CREATED_ITEMS+=("$abs")
        printf '%s\n' "$abs" >> "$TX_SUDO_NEW_LOG"
    fi
}

echo "==> [1/7] Cài các gói phụ thuộc trên Ubuntu 26.04 (cần sudo)..."
if [[ "$SKIP_APT" -eq 1 ]]; then
    echo "    [skip] Bỏ qua apt-get install (LILZIEUS_SKIP_APT=1)."
    if [[ -n "${LILZIEUS_TEST_GROUPS_BEFORE:-}" ]]; then
        read -r -a GROUPS_BEFORE <<< "$LILZIEUS_TEST_GROUPS_BEFORE"
    fi
    if [[ -n "${LILZIEUS_TEST_GROUPS_ADDED:-}" ]]; then
        read -r -a GROUPS_ADDED <<< "$LILZIEUS_TEST_GROUPS_ADDED"
    fi
else
    # Record which APT packages were already installed vs newly added by this installer
    declare -A INSTALLED_APT_MAP=()
    while IFS=$'\t' read -r pkg status; do
        if [[ "$status" == "install ok installed" ]]; then
            INSTALLED_APT_MAP[$pkg]=1
        fi
    done < <(dpkg-query -W -f='${Package}\t${Status}\n' 2>/dev/null || true)

    for pkg in "${APT_PKGS[@]}"; do
        if [[ -n "${INSTALLED_APT_MAP[$pkg]+x}" ]]; then
            APT_ALREADY_PRESENT+=("$pkg")
        else
            APT_NEWLY_INSTALLED+=("$pkg")
        fi
    done

    run_privileged apt-get update
    run_privileged apt-get install -y "${APT_PKGS[@]}"

    # Record initial membership for i2c/video before adding user
    cur_groups="$(id -nG "$CURRENT_USER" 2>/dev/null || true)"
    for grp in i2c video; do
        if getent group "$grp" >/dev/null 2>&1; then
            if grep -qw "$grp" <<< "$cur_groups"; then
                GROUPS_BEFORE+=("$grp")
            else
                if run_privileged usermod -aG "$grp" "$CURRENT_USER" >/dev/null 2>&1; then
                    GROUPS_ADDED+=("$grp")
                fi
            fi
        fi
    done
fi

echo "==> [2/7] Chuẩn bị, xác thực SHA-256 và cài binary Hyprland 0.57.2 + Quickshell vào ~/.local..."
BIN_SRC_DIR="$SCRIPT_DIR"
BINARY_SOURCE=""
BINARY_SHA256=""
BINARY_VERIFICATION=""
BUILD_MANIFEST_SRC=""

if [[ -n "${LILZIEUS_BIN_ARCHIVE:-}" ]]; then
    echo "    Dùng gói binary cục bộ: $LILZIEUS_BIN_ARCHIVE"
    archive_base="$(basename "$LILZIEUS_BIN_ARCHIVE")"
    archive_dir="$(cd -- "$(dirname -- "$LILZIEUS_BIN_ARCHIVE")" && pwd)"
    if [[ -n "${LILZIEUS_BIN_SHA256:-}" ]]; then
        printf '%s  %s\n' "$LILZIEUS_BIN_SHA256" "$LILZIEUS_BIN_ARCHIVE" | sha256sum -c -
        BINARY_SHA256="$LILZIEUS_BIN_SHA256"
        BINARY_VERIFICATION="explicit-env-sha256"
    elif [[ -f "$archive_dir/SHA256SUMS.txt" ]] && grep -qE "[[:space:]]${archive_base}$" "$archive_dir/SHA256SUMS.txt"; then
        grep -E "[[:space:]]${archive_base}$" "$archive_dir/SHA256SUMS.txt" > "$TMP_WORK/expected.sha256"
        (cd "$archive_dir" && sha256sum -c "$TMP_WORK/expected.sha256")
        BINARY_SHA256="$(awk '{print $1}' "$TMP_WORK/expected.sha256" | head -n1)"
        BINARY_VERIFICATION="sibling-sha256sums"
    elif [[ -f "$SCRIPT_DIR/SHA256SUMS.txt" ]] && grep -qE "[[:space:]]${archive_base}$" "$SCRIPT_DIR/SHA256SUMS.txt"; then
        grep -E "[[:space:]]${archive_base}$" "$SCRIPT_DIR/SHA256SUMS.txt" > "$TMP_WORK/expected.sha256"
        (cd "$archive_dir" && sha256sum -c "$TMP_WORK/expected.sha256")
        BINARY_SHA256="$(awk '{print $1}' "$TMP_WORK/expected.sha256" | head -n1)"
        BINARY_VERIFICATION="repo-pinned-sha256"
    elif [[ "$ALLOW_UNVERIFIED_LOCAL" -eq 1 ]]; then
        echo "    CẢNH BÁO (--allow-unverified-local): Bỏ qua xác thực SHA-256 cho $LILZIEUS_BIN_ARCHIVE!" >&2
        BINARY_SHA256="$(sha256sum "$LILZIEUS_BIN_ARCHIVE" | awk '{print $1}')"
        BINARY_VERIFICATION="unverified-local-opt-in"
    else
        echo "LỖI BẢO MẬT: Không tìm thấy SHA-256 để xác thực $LILZIEUS_BIN_ARCHIVE." >&2
        echo "Hãy cung cấp LILZIEUS_BIN_SHA256, file SHA256SUMS.txt đi kèm, hoặc truyền --allow-unverified-local nếu đang dev/test." >&2
        exit 1
    fi
    BINARY_SOURCE="local-archive"
    tar -xzf "$LILZIEUS_BIN_ARCHIVE" -C "$TMP_WORK"
    BIN_SRC_DIR="$TMP_WORK"
elif [[ "$BUILD_FROM_SOURCE" -eq 1 ]]; then
    echo "    Đang tự biên dịch binary từ mã nguồn qua scripts/build-binaries.sh..."
    bash "$SCRIPT_DIR/scripts/build-binaries.sh" --out-dir "$TMP_WORK/built"
    (cd "$TMP_WORK/built" && sha256sum -c SHA256SUMS.txt)
    BINARY_SOURCE="source-build"
    BINARY_SHA256="$(awk '{print $1}' "$TMP_WORK/built/SHA256SUMS.txt" | head -n1)"
    BINARY_VERIFICATION="local-source-build-sha256"
    if [[ -f "$TMP_WORK/built/BUILD_MANIFEST.json" ]]; then
        BUILD_MANIFEST_SRC="$TMP_WORK/built/BUILD_MANIFEST.json"
    fi
    tar -xzf "$TMP_WORK/built/$BINARY_ARCHIVE" -C "$TMP_WORK"
    BIN_SRC_DIR="$TMP_WORK"
elif [[ -x "$SCRIPT_DIR/opt/hyprland-0.57.2/bin/Hyprland" && -x "$SCRIPT_DIR/bin/quickshell" ]]; then
    echo "    Phát hiện binary dựng sẵn trong thư mục repo cục bộ ($SCRIPT_DIR)."
    if [[ -f "$SCRIPT_DIR/BUILD_MANIFEST.json" ]]; then
        echo "    Đang xác thực SHA-256 toàn bộ binary cục bộ đối chiếu với BUILD_MANIFEST.json..."
        python3 - "$SCRIPT_DIR" "$SCRIPT_DIR/BUILD_MANIFEST.json" <<'PYEOF'
import hashlib, json, sys
from pathlib import Path

root = Path(sys.argv[1])
manifest = json.loads(Path(sys.argv[2]).read_text())
expected = manifest.get("staged_files_sha256") or {}
if not expected:
    print("LỖI BẢO MẬT: BUILD_MANIFEST.json không có staged_files_sha256.", file=sys.stderr)
    sys.exit(1)

def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

for rel, want in sorted(expected.items()):
    fp = root / rel
    if not fp.is_file():
        print(f"LỖI BẢO MẬT: Thiếu binary cục bộ theo BUILD_MANIFEST.json: {rel}", file=sys.stderr)
        sys.exit(1)
    got = sha256_file(fp)
    if got != want:
        print(f"LỖI BẢO MẬT: SHA-256 không khớp cho {rel} (got={got}, want={want})", file=sys.stderr)
        sys.exit(1)
PYEOF
        BINARY_SOURCE="local-tree"
        BINARY_SHA256="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("archive_sha256",""))' "$SCRIPT_DIR/BUILD_MANIFEST.json")"
        BINARY_VERIFICATION="local-build-manifest-sha256"
        BUILD_MANIFEST_SRC="$SCRIPT_DIR/BUILD_MANIFEST.json"
        echo "    SHA-256 binary cục bộ hợp lệ theo BUILD_MANIFEST.json!"
    elif [[ "$ALLOW_UNVERIFIED_LOCAL" -eq 1 ]]; then
        echo "    CẢNH BÁO (--allow-unverified-local): Cài binary cục bộ trong working tree KHÔNG qua xác thực SHA-256!" >&2
        BINARY_SOURCE="local-tree"
        BINARY_SHA256=""
        BINARY_VERIFICATION="unverified-local-opt-in"
    else
        echo "LỖI BẢO MẬT: Phát hiện binary cục bộ trong $SCRIPT_DIR/{opt,bin} nhưng không có BUILD_MANIFEST.json để xác thực SHA-256." >&2
        echo "Không cho phép bỏ qua kiểm tra SHA-256 âm thầm. Hãy:" >&2
        echo "  1) Xóa thư mục opt/ cục bộ để tải gói binary đã xác thực từ GitHub Releases, HOẶC" >&2
        echo "  2) Đặt BUILD_MANIFEST.json hợp lệ vào thư mục repo, HOẶC" >&2
        echo "  3) Truyền --allow-unverified-local nếu bạn chủ động dùng binary tự build cục bộ." >&2
        exit 1
    fi
else
    DL_BASE="https://github.com/${REPO_SLUG}/releases/download/${RELEASE_TAG}"
    echo "    Tải gói binary từ GitHub Releases (${RELEASE_TAG})..."
    curl -fL --retry 3 --progress-bar "$DL_BASE/$BINARY_ARCHIVE" -o "$TMP_WORK/$BINARY_ARCHIVE"

    if [[ "$RELEASE_TAG" == "$DEFAULT_RELEASE_TAG" && -f "$SCRIPT_DIR/SHA256SUMS.txt" ]] && grep -qE "[[:space:]]${BINARY_ARCHIVE}$" "$SCRIPT_DIR/SHA256SUMS.txt"; then
        echo "    Kiểm tra SHA-256 đối chiếu với SHA256SUMS.txt đã pin trong repo git..."
        grep -E "[[:space:]]${BINARY_ARCHIVE}$" "$SCRIPT_DIR/SHA256SUMS.txt" > "$TMP_WORK/expected.sha256"
        BINARY_VERIFICATION="repo-pinned-sha256"
    else
        echo "    Tải SHA256SUMS.txt từ GitHub Releases để kiểm tra toàn vẹn tải xuống..."
        echo "    (Lưu ý: SHA256SUMS.txt từ cùng release chỉ kiểm tra toàn vẹn file tải; dùng --verify-attestation để xác thực chữ ký SLSA.)"
        curl -fsSL "$DL_BASE/SHA256SUMS.txt" -o "$TMP_WORK/expected.sha256"
        BINARY_VERIFICATION="release-sha256"
    fi

    if ! (cd "$TMP_WORK" && sha256sum -c expected.sha256); then
        echo "LỖI BẢO MẬT: SHA-256 của $BINARY_ARCHIVE không khớp! Dừng cài đặt." >&2
        exit 1
    fi
    BINARY_SHA256="$(awk '{print $1}' "$TMP_WORK/expected.sha256" | head -n1)"
    echo "    SHA-256 hợp lệ!"

    if [[ "$VERIFY_ATTESTATION" -eq 1 ]]; then
        if ! command -v gh >/dev/null 2>&1; then
            echo "LỖI: --verify-attestation yêu cầu GitHub CLI (gh) đã cài và đăng nhập." >&2
            exit 1
        fi
        echo "    Đang xác thực SLSA Build Provenance qua gh attestation verify..."
        gh attestation verify "$TMP_WORK/$BINARY_ARCHIVE" --repo "$REPO_SLUG"
        BINARY_VERIFICATION="${BINARY_VERIFICATION}+slsa-attestation"
    fi

    BINARY_SOURCE="github-release:${RELEASE_TAG}"
    tar -xzf "$TMP_WORK/$BINARY_ARCHIVE" -C "$TMP_WORK"
    BIN_SRC_DIR="$TMP_WORK"
fi

# Start persistent transaction journal & arm rollback BEFORE mutating anything in $HOME or system!
begin_transaction

mkdir -p "$HOME/.local/bin" "$HOME/.local/opt"
backup_path ".local/opt/hyprland-0.57.2"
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
        backup_path ".local/bin/$b"
        rm -f "$HOME/.local/bin/$b"
        install -m 0755 "$BIN_SRC_DIR/bin/$b" "$HOME/.local/bin/$b"
    fi
done
if [[ -f "$HOME/.local/bin/quickshell" ]]; then
    backup_path ".local/bin/qs"
    rm -f "$HOME/.local/bin/qs"
    ln -sf "$HOME/.local/bin/quickshell" "$HOME/.local/bin/qs"
fi

for w in hyprland-0.57.2 cmatrix; do
    if [[ -f "$SCRIPT_DIR/bin/$w" ]]; then
        backup_path ".local/bin/$w"
        rm -f "$HOME/.local/bin/$w"
        install -m 0755 "$SCRIPT_DIR/bin/$w" "$HOME/.local/bin/$w"
    fi
done
if [[ -x /usr/bin/brave-browser-stable && -f "$SCRIPT_DIR/bin/brave-browser-stable" ]]; then
    backup_path ".local/bin/brave-browser-stable"
    rm -f "$HOME/.local/bin/brave-browser-stable"
    install -m 0755 "$SCRIPT_DIR/bin/brave-browser-stable" "$HOME/.local/bin/brave-browser-stable"
fi
if [[ -f "$HOME/.local/bin/hyprsunset" ]] && readelf -h "$HOME/.local/bin/hyprsunset" >/dev/null 2>&1; then
    patchelf --set-rpath '$ORIGIN/../opt/hyprland-0.57.2/lib' "$HOME/.local/bin/hyprsunset"
fi

# Fault-injection hook for automated rollback testing (binary stage)
if [[ "${LILZIEUS_TEST_FAIL_STEP:-}" == "post_binaries" ]]; then
    false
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
mkdir -p "$HOME/.config"

for d in "${CORE_CONFIG_DIRS[@]}"; do
    backup_path ".config/$d"
    rm -rf "$HOME/.config/$d"
    if [[ -d "$SCRIPT_DIR/config/$d" ]]; then
        cp -a "$SCRIPT_DIR/config/$d" "$HOME/.config/$d"
    fi
done

# Populate Quickshell UI fonts from the single canonical copy in fonts/lilzieus/
if [[ -d "$HOME/.config/quickshell" && -d "$SCRIPT_DIR/fonts/lilzieus" ]]; then
    mkdir -p "$HOME/.config/quickshell/fonts"
    for qf in GoogleSansFlex.ttf LucidPoster.ttf TablerIconsBar.ttf OFL-Barlow.txt OFL-GoogleSansFlex.txt; do
        if [[ -f "$SCRIPT_DIR/fonts/lilzieus/$qf" ]]; then
            cp -a "$SCRIPT_DIR/fonts/lilzieus/$qf" "$HOME/.config/quickshell/fonts/$qf"
        fi
    done
fi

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
    rm -rf "${HOME:?}/$su"
    src_rel="${su#.config/}"
    if [[ -e "$SCRIPT_DIR/config/$src_rel" ]]; then
        mkdir -p "$(dirname "$HOME/$su")"
        cp -a "$SCRIPT_DIR/config/$src_rel" "$HOME/$su"
    fi
done

# Fault-injection / signal hooks for automated rollback tests
if [[ "${LILZIEUS_TEST_FAIL_STEP:-}" == "post_config" ]]; then
    false
elif [[ "${LILZIEUS_TEST_FAIL_STEP:-}" == "sigint_self" ]]; then
    kill -INT "$$"
elif [[ "${LILZIEUS_TEST_FAIL_STEP:-}" == "sigterm_self" ]]; then
    kill -TERM "$$"
elif [[ "${LILZIEUS_TEST_FAIL_STEP:-}" == "crash_without_rollback" ]]; then
    # Simulate sudden SIGKILL / power loss: disarm traps and exit non-zero leaving TX_FILE in status=installing
    ROLLBACK_ARMED=0
    trap - ERR INT TERM
    exit 99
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
# Rescue any real user/app profiles created inside ~/.local/share/lilzieus-session/config BEFORE
# backing up or replacing lilzieus-session so upgrades never wipe newly installed app profiles.
preserve_session_app_configs "$BACKUP_DIR" "$STAMP"
if [[ -d "$BACKUP_DIR/session-config" ]]; then
    backed_up=1
fi
backup_path ".local/share/lilzieus-session"
rm -rf "$HOME/.local/share/lilzieus-session"
mkdir -p "$HOME/.local/share/lilzieus-session/config/gtk-3.0" "$HOME/.local/share/lilzieus-session/config/gtk-4.0"
cp -a "$SCRIPT_DIR/session/dconf-profile" "$HOME/.local/share/lilzieus-session/dconf-profile"
cp -a "$SCRIPT_DIR/session/config/gtk-3.0/"* "$HOME/.local/share/lilzieus-session/config/gtk-3.0/"
cp -a "$SCRIPT_DIR/session/config/gtk-4.0/"* "$HOME/.local/share/lilzieus-session/config/gtk-4.0/"
sed -i 's/^gtk-icon-theme-name=.*/gtk-icon-theme-name=Papirus-Dark/' \
    "$HOME/.local/share/lilzieus-session/config/gtk-3.0/settings.ini" \
    "$HOME/.local/share/lilzieus-session/config/gtk-4.0/settings.ini"

# Link non-GTK ~/.config dirs into isolated session config so theme.py can pre-render before first login
for item in "$HOME/.config"/* "$HOME/.config"/.[!.]* "$HOME/.config"/..?*; do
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
    backup_path ".local/share/icons/Lilzieus-Obsidian"
    backup_path ".icons/Lilzieus-Obsidian"
    mkdir -p "$HOME/.local/share/icons/default" "$HOME/.icons/default"
    rm -rf "$HOME/.local/share/icons/Lilzieus-Obsidian"
    cp -a "$SCRIPT_DIR/icons/Lilzieus-Obsidian" "$HOME/.local/share/icons/Lilzieus-Obsidian"
    cp -a "$SCRIPT_DIR/icons/default/index.theme" "$HOME/.local/share/icons/default/index.theme"
    cp -a "$SCRIPT_DIR/icons/default/index.theme" "$HOME/.icons/default/index.theme"
    ln -sfn "$HOME/.local/share/icons/Lilzieus-Obsidian" "$HOME/.icons/Lilzieus-Obsidian"
fi

if [[ "$backed_up" -eq 1 ]]; then
    echo "    Đã backup toàn bộ file/config cũ vào: $BACKUP_DIR"
fi

echo "==> [6/7] Cài font chữ, hình nền và trạng thái theme..."
mkdir -p "$HOME/.local/share/fonts" "$HOME/Pictures/Wallpapers" "$STATE_DIR" "$HOME/.cache/lilzieus"
backup_path ".local/share/fonts/lilzieus"
rm -rf "$HOME/.local/share/fonts/lilzieus"
cp -a "$SCRIPT_DIR/fonts/lilzieus" "$HOME/.local/share/fonts/lilzieus"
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

backup_path ".local/state/lilzieus/state.json"
STATE_JSON="$STATE_DIR/state.json"
PRESERVE_STATE=0
if [[ "$IS_UPGRADE" -eq 1 && -f "$STATE_JSON" ]] && python3 -m json.tool "$STATE_JSON" >/dev/null 2>&1; then
    PRESERVE_STATE=1
    echo "    Giữ nguyên lựa chọn theme/hình nền hiện có trong ~/.local/state/lilzieus/state.json."
fi

if [[ "$PRESERVE_STATE" -eq 0 ]]; then
    cat > "$STATE_JSON" <<EOF
{
  "mode": "wallpaper",
  "preset": "tokyo-night",
  "mode_appearance": "dark",
  "wallpaper": "$DEFAULT_WP",
  "colorgen": true
}
EOF
fi

if [[ -n "$DEFAULT_WP" && -f "$DEFAULT_WP" && ! -f "$HOME/.cache/lilzieus/last-wallpaper" ]]; then
    printf '%s\n' "$DEFAULT_WP" > "$HOME/.cache/lilzieus/last-wallpaper"
    ln -sf "$DEFAULT_WP" "$HOME/.cache/lilzieus/current-still.png"
fi

if [[ -n "$BUILD_MANIFEST_SRC" && -f "$BUILD_MANIFEST_SRC" ]]; then
    backup_path ".local/state/lilzieus/BUILD_MANIFEST.json"
    cp -a "$BUILD_MANIFEST_SRC" "$STATE_DIR/BUILD_MANIFEST.json"
fi

# Pre-generate initial Matugen/Quickshell palette inside isolated session so first login is styled immediately
if [[ -f "$HOME/.config/lilzieus/bin/theme.py" && "${LILZIEUS_SKIP_THEME_APPLY:-0}" -eq 0 ]]; then
    if [[ "$PRESERVE_STATE" -eq 1 ]]; then
        python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 || true
    elif [[ -n "$DEFAULT_WP" && -f "$DEFAULT_WP" ]]; then
        python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$DEFAULT_WP" >/dev/null 2>&1 \
            || python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 \
            || true
    else
        python3 "$HOME/.config/lilzieus/bin/theme.py" apply >/dev/null 2>&1 || true
    fi
fi

echo "==> [7/7] Đăng ký session Hyprland vào GDM và ghi manifest JSON v3..."
tmp_desktop="$TMP_WORK/hyprland-lilzieus.desktop"
sed "s|__HOME__|$HOME|g" "$SCRIPT_DIR/wayland-sessions/hyprland-lilzieus.desktop" > "$tmp_desktop"
SESSION_DESKTOP="$SESSION_DIR/hyprland-lilzieus.desktop"
backup_sudo_path "$SESSION_DESKTOP"
run_privileged mkdir -p "$SESSION_DIR"
run_privileged install -m 0644 "$tmp_desktop" "$SESSION_DESKTOP"

# Fault-injection hook for testing post-session rollback
if [[ "${LILZIEUS_TEST_FAIL_STEP:-}" == "post_session" ]]; then
    false
fi

# Clean stale /usr/local/bin/{quickshell,qs} ONLY when upgrading from older Lilzieus v1/v2 installs
# (never touch user-installed /usr/local/bin/quickshell on a fresh install)
if [[ "$NO_SUDO" -eq 0 && "$IS_UPGRADE" -eq 1 && "$PREV_SCHEMA_VERSION" -lt 3 ]]; then
    if [[ -e /usr/local/bin/quickshell || -L /usr/local/bin/qs ]]; then
        run_privileged rm -f /usr/local/bin/quickshell /usr/local/bin/qs
    fi
fi

if [[ "$SKIP_SYSTEMCTL" -eq 0 ]]; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    systemctl --user enable --now wallpaper-random.timer >/dev/null 2>&1 || true
fi

# Commit transaction: write backup metadata + pure-data JSON manifest v3 atomically, enforce retention
MANIFEST_BACKUP_LIST="$TMP_WORK/backup_items.txt"
MANIFEST_CREATED_LIST="$TMP_WORK/created_items.txt"
MANIFEST_SUDO_BAK_LIST="$TMP_WORK/sudo_backup_items.txt"
MANIFEST_SUDO_NEW_LIST="$TMP_WORK/sudo_created_items.txt"
MANIFEST_APT_NEW_LIST="$TMP_WORK/apt_new.txt"
MANIFEST_APT_OLD_LIST="$TMP_WORK/apt_old.txt"
MANIFEST_GRP_OLD_LIST="$TMP_WORK/grp_old.txt"
MANIFEST_GRP_NEW_LIST="$TMP_WORK/grp_new.txt"

printf '%s\n' "${BACKUP_ITEMS[@]:-}" > "$MANIFEST_BACKUP_LIST"
printf '%s\n' "${CREATED_ITEMS[@]:-}" > "$MANIFEST_CREATED_LIST"
printf '%s\n' "${SUDO_BACKUP_ITEMS[@]:-}" > "$MANIFEST_SUDO_BAK_LIST"
printf '%s\n' "${SUDO_CREATED_ITEMS[@]:-}" > "$MANIFEST_SUDO_NEW_LIST"
printf '%s\n' "${APT_NEWLY_INSTALLED[@]:-}" > "$MANIFEST_APT_NEW_LIST"
printf '%s\n' "${APT_ALREADY_PRESENT[@]:-}" > "$MANIFEST_APT_OLD_LIST"
printf '%s\n' "${GROUPS_BEFORE[@]:-}" > "$MANIFEST_GRP_OLD_LIST"
printf '%s\n' "${GROUPS_ADDED[@]:-}" > "$MANIFEST_GRP_NEW_LIST"

python3 - "$MANIFEST_JSON" "$LEGACY_MANIFEST_ENV" "$STAMP" "$RELEASE_TAG" "$PREV_RELEASE_TAG" \
    "$BACKUP_DIR" "$backed_up" "$KEEP_SHELL" "$NO_VIETNAMESE" "$KEEP_UPGRADE_BACKUPS" \
    "$MANIFEST_BACKUP_LIST" "$MANIFEST_CREATED_LIST" "$MANIFEST_SUDO_BAK_LIST" "$MANIFEST_SUDO_NEW_LIST" \
    "$MANIFEST_APT_NEW_LIST" "$MANIFEST_APT_OLD_LIST" "$MANIFEST_GRP_OLD_LIST" "$MANIFEST_GRP_NEW_LIST" \
    "$BINARY_SOURCE" "$BINARY_SHA256" "$BINARY_VERIFICATION" <<'PYEOF'
import hashlib, json, os, re, shlex, shutil, sys
from pathlib import Path

manifest_path = Path(sys.argv[1])
legacy_env = Path(sys.argv[2])
stamp = sys.argv[3]
release_tag = sys.argv[4]
prev_release_tag = sys.argv[5]
cur_backup_dir = sys.argv[6]
has_backed_up = sys.argv[7] == "1"
keep_shell = sys.argv[8] == "1"
no_vn = sys.argv[9] == "1"
keep_upgrade_limit = max(1, int(sys.argv[10] or "5"))

def read_lines(p: str) -> list[str]:
    return [x for x in Path(p).read_text().splitlines() if x]

new_backup_items = read_lines(sys.argv[11])
new_created_items = read_lines(sys.argv[12])
new_sudo_bak = read_lines(sys.argv[13])
new_sudo_new = read_lines(sys.argv[14])
apt_new = read_lines(sys.argv[15])
apt_old = read_lines(sys.argv[16])
grp_old = read_lines(sys.argv[17])
grp_new = read_lines(sys.argv[18])
binary_source = sys.argv[19]
binary_sha256 = sys.argv[20]
binary_verification = sys.argv[21]
home = Path(os.environ["HOME"])

# Paths that older v1/v2 installs always created without tracking in manifest
LEGACY_OWNED_ON_UPGRADE = {
    ".local/opt/hyprland-0.57.2",
    ".local/bin/quickshell",
    ".local/bin/qs",
    ".local/bin/awww",
    ".local/bin/awww-daemon",
    ".local/bin/hypridle",
    ".local/bin/hyprsunset",
    ".local/bin/matugen",
    ".local/bin/mpvpaper",
    ".local/bin/mpvpaper-holder",
    ".local/bin/hyprland-0.57.2",
    ".local/bin/cmatrix",
    ".local/bin/brave-browser-stable",
    ".local/share/lilzieus-session",
    ".local/share/fonts/lilzieus",
    ".local/share/icons/Lilzieus-Obsidian",
    ".icons/Lilzieus-Obsidian",
    ".local/state/lilzieus/state.json",
}

def parse_legacy_env(path: Path) -> dict:
    data = {
        "schema_version": 1,
        "backup_dir": "",
        "backup_items": [],
        "created_items": [],
        "installed_at": stamp,
    }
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

cur_backup_path = Path(cur_backup_dir)
cur_backup_effective = cur_backup_dir if has_backed_up else ""

# Write metadata.json inside current backup directory if anything was backed up (or keep clean audit trail)
if has_backed_up:
    cur_backup_path.mkdir(parents=True, exist_ok=True)
    meta = {
        "kind": "upgrade" if prev else "pre-install",
        "timestamp": stamp,
        "from_release": prev_release_tag if prev else "",
        "to_release": release_tag,
        "home_backup_items": new_backup_items,
        "home_created_items": new_created_items,
        "sudo_backup_items": new_sudo_bak,
        "sudo_created_items": new_sudo_new,
    }
    (cur_backup_path / "metadata.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False) + "\n")
else:
    # Remove empty scratch backup dir (only containing tx-*.log) when nothing needed backup
    shutil.rmtree(cur_backup_path, ignore_errors=True)

if prev:
    prev_schema = int(prev.get("schema_version", 1))
    installed_at = prev.get("installed_at", stamp)
    orig_backup_dir = prev.get("backup_dir", "")
    orig_backup_items = list(prev.get("backup_items", []))
    orig_created_items = list(prev.get("created_items", []))
    known = set(orig_backup_items) | set(orig_created_items)

    for rel in new_backup_items:
        if rel not in known:
            if prev_schema < 3 and rel in LEGACY_OWNED_ON_UPGRADE:
                orig_created_items.append(rel)
                known.add(rel)
                continue
            if orig_backup_dir and cur_backup_effective:
                src = Path(cur_backup_effective) / "home" / rel
                dst = Path(orig_backup_dir) / "home" / rel
                if src.exists() or src.is_symlink():
                    dst.parent.mkdir(parents=True, exist_ok=True)
                    if src.is_dir() and not src.is_symlink():
                        shutil.copytree(src, dst, symlinks=True, dirs_exist_ok=True)
                    else:
                        shutil.copy2(src, dst, follow_symlinks=False)
            elif not orig_backup_dir and cur_backup_effective:
                orig_backup_dir = cur_backup_effective
            orig_backup_items.append(rel)
            known.add(rel)

    for rel in new_created_items:
        if rel not in known:
            orig_created_items.append(rel)
            known.add(rel)

    # Merge sudo_managed entries preserving original existed_before / backup_path
    prev_sudo_map = {}
    for entry in prev.get("sudo_managed") or []:
        if isinstance(entry, dict) and entry.get("path"):
            prev_sudo_map[entry["path"]] = entry
    for p in prev.get("sudo_installed") or []:
        if p not in prev_sudo_map:
            prev_sudo_map[p] = {"path": p, "existed_before": False, "backup_path": ""}

    for abs_p in new_sudo_bak:
        if abs_p not in prev_sudo_map:
            rel_sys = abs_p.lstrip("/")
            if orig_backup_dir and cur_backup_effective:
                src = Path(cur_backup_effective) / "system" / rel_sys
                dst = Path(orig_backup_dir) / "system" / rel_sys
                if src.exists() or src.is_symlink():
                    dst.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(src, dst, follow_symlinks=False)
                bpath = str(dst)
            else:
                bpath = str(Path(cur_backup_effective) / "system" / rel_sys) if cur_backup_effective else ""
            prev_sudo_map[abs_p] = {"path": abs_p, "existed_before": True, "backup_path": bpath}
    for abs_p in new_sudo_new:
        if abs_p not in prev_sudo_map:
            prev_sudo_map[abs_p] = {"path": abs_p, "existed_before": False, "backup_path": ""}

    sudo_managed = list(prev_sudo_map.values())

    # Merge upgrade backup history + enforce retention (NEVER deleting orig_backup_dir)
    upgrade_backups = list(prev.get("upgrade_backups") or [])
    if cur_backup_effective and cur_backup_effective != orig_backup_dir:
        upgrade_backups.append({
            "dir": cur_backup_effective,
            "timestamp": stamp,
            "from_release": prev_release_tag,
            "to_release": release_tag,
            "item_count": len(new_backup_items) + len(new_sudo_bak),
        })
    while len(upgrade_backups) > keep_upgrade_limit:
        evict = upgrade_backups.pop(0)
        evict_dir = evict.get("dir", "")
        if evict_dir and evict_dir != orig_backup_dir:
            shutil.rmtree(evict_dir, ignore_errors=True)

    # Preserve original system_changes (apt/groups added across installs)
    prev_sys = prev.get("system_changes") or {}
    merged_apt_old = sorted(set(prev_sys.get("apt_already_present") or []) | set(apt_old))
    merged_apt_new = sorted((set(prev_sys.get("apt_newly_installed") or []) | set(apt_new)) - set(merged_apt_old))
    merged_grp_old = sorted(set(prev_sys.get("groups_before") or []) | set(grp_old))
    merged_grp_new = sorted((set(prev_sys.get("groups_added") or []) | set(grp_new)) - set(merged_grp_old))

    backup_dir = orig_backup_dir
    backup_items = orig_backup_items
    created_items = orig_created_items
else:
    installed_at = stamp
    backup_dir = cur_backup_effective
    backup_items = new_backup_items
    created_items = new_created_items
    sudo_managed = []
    for abs_p in new_sudo_bak:
        rel_sys = abs_p.lstrip("/")
        bpath = str(Path(cur_backup_effective) / "system" / rel_sys) if cur_backup_effective else ""
        sudo_managed.append({"path": abs_p, "existed_before": True, "backup_path": bpath})
    for abs_p in new_sudo_new:
        sudo_managed.append({"path": abs_p, "existed_before": False, "backup_path": ""})
    upgrade_backups = []
    merged_apt_old = sorted(set(apt_old))
    merged_apt_new = sorted(set(apt_new))
    merged_grp_old = sorted(set(grp_old))
    merged_grp_new = sorted(set(grp_new))

# Compute SHA-256 of editable/config managed files for user-edit detection in uninstall.sh
HASH_SKIP_PREFIXES = (
    ".local/opt/",
    ".local/bin/",
    ".local/share/fonts/",
    ".local/share/icons/Lilzieus-Obsidian",
    ".local/share/lilzieus-session",
    ".icons/Lilzieus-Obsidian",
)

def should_hash(rel: str) -> bool:
    for pref in HASH_SKIP_PREFIXES:
        if rel == pref.rstrip("/") or rel.startswith(pref):
            return False
    return True

def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

managed_roots = sorted(set(backup_items + created_items))
installed_hashes = {}

for rel in managed_roots:
    if not should_hash(rel):
        continue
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
    "schema_version": 3,
    "status": "installed",
    "installed_by": "hyprland-lilzieus",
    "release_tag": release_tag,
    "installed_at": installed_at,
    "updated_at": stamp,
    "restore_policy": "pre-first-install",
    "options": {
        "keep_shell": keep_shell,
        "no_vietnamese": no_vn,
    },
    "binary_provenance": {
        "source": binary_source,
        "archive_sha256": binary_sha256,
        "verification": binary_verification,
    },
    "backup_dir": backup_dir,
    "backup_items": backup_items,
    "created_items": created_items,
    "shared_items": shared_items,
    "cache_dirs": [".cache/lilzieus"],
    "sudo_managed": sudo_managed,
    "sudo_installed": [e["path"] for e in sudo_managed],
    "upgrade_backups": upgrade_backups,
    "system_changes": {
        "apt_already_present": merged_apt_old,
        "apt_newly_installed": merged_apt_new,
        "groups_before": merged_grp_old,
        "groups_added": merged_grp_new,
    },
    "installed_hashes": installed_hashes,
}

manifest_path.parent.mkdir(parents=True, exist_ok=True)
tmp_out = manifest_path.with_suffix(".json.tmp")
tmp_out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
os.replace(tmp_out, manifest_path)
PYEOF

# Transaction committed — remove active transaction file and disarm traps
rm -f "$TX_FILE"
rm -f "$BACKUP_DIR"/tx-*.log 2>/dev/null || true
if [[ -f "$LEGACY_MANIFEST_ENV" ]]; then
    rm -f "$LEGACY_MANIFEST_ENV"
fi
ROLLBACK_ARMED=0
TX_ACTIVE=0
trap - ERR INT TERM

if [[ "$IS_UPGRADE" -eq 1 ]]; then
    echo "    Đã cập nhật manifest JSON v3 (giữ nguyên backup gốc ban đầu & lịch sử upgrade tối đa ${KEEP_UPGRADE_BACKUPS} bản)."
fi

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
echo "  Lưu ý: Khi chạy ./uninstall.sh, toàn bộ file/config/binary cũ trước lần cài"
echo "  đầu tiên sẽ được tự động khôi phục (kèm kiểm tra file bạn đã tự chỉnh qua SHA-256)."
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
