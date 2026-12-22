#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    echo "Lỗi: Đừng chạy bằng sudo trực tiếp. Hãy chạy: ./uninstall.sh"
    exit 1
fi

SESSION_DIR="${LILZIEUS_SESSION_DIR:-/usr/share/wayland-sessions}"
NO_SUDO="${LILZIEUS_NO_SUDO:-0}"
SKIP_SYSTEMCTL="${LILZIEUS_SKIP_SYSTEMCTL:-0}"

FORCE=0
DRY_RUN=0
ASSUME_YES=0
KEEP_SHARED=0
PURGE=0

usage() {
    cat <<'EOF'
Sử dụng: ./uninstall.sh [tùy chọn]

Tùy chọn:
  --dry-run        Xem trước những gì sẽ gỡ, khôi phục và danh sách file bạn đã tự chỉnh (không sửa máy)
  -y, --yes        Gỡ tự động không hỏi xác nhận
  --keep-shared    Chỉ gỡ phần của Hyprland/Quickshell, giữ nguyên config dùng chung (.zshrc, kitty, starship, btop, cava, fastfetch, brave-flags, fcitx5)
  --purge          Xóa sạch cả thư mục backup ~/.local/share/lilzieus-backups/ (KHÔNG tạo bản lưu dự phòng pre-uninstall)
  --force          Bỏ qua kiểm tra nhận diện cài đặt (chỉ dùng nếu manifest/session đã bị xóa tay trước đó)
  -h, --help       Hiện hướng dẫn này
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)     DRY_RUN=1; shift ;;
        -y|--yes)      ASSUME_YES=1; shift ;;
        --keep-shared) KEEP_SHARED=1; shift ;;
        --purge)       PURGE=1; shift ;;
        --force)       FORCE=1; shift ;;
        -h|--help)     usage; exit 0 ;;
        *)             echo "Lỗi: Tham số không hợp lệ: $1"; usage; exit 1 ;;
    esac
done

run_privileged() {
    if [[ "$NO_SUDO" -eq 1 ]]; then
        "$@"
    else
        sudo "$@"
    fi
}

MANIFEST_JSON="$HOME/.local/state/lilzieus/install-manifest.json"
LEGACY_MANIFEST_ENV="$HOME/.local/state/lilzieus/install-manifest.env"
LEGACY_BACKUP="$(find "$HOME" -maxdepth 1 -type d -name '.config-backup-lilzieus-*' 2>/dev/null | sort | head -n 1 || true)"

is_installed=0
if [[ -f "$MANIFEST_JSON" \
   || -f "$LEGACY_MANIFEST_ENV" \
   || -f "$SESSION_DIR/hyprland-lilzieus.desktop" \
   || -d "$HOME/.local/opt/hyprland-0.57.2" \
   || -d "$HOME/.local/share/lilzieus-session" ]]; then
    is_installed=1
fi

if [[ "$is_installed" -eq 0 && "$FORCE" -eq 0 ]]; then
    echo "Không phát hiện cài đặt Hyprland lilzieus trên máy này."
    echo "Dừng để tránh đụng vào config sẵn có của bạn (dùng --force nếu thực sự muốn ép gỡ)."
    exit 1
fi

TMP_WORK="$(mktemp -d)"
trap 'rm -rf "$TMP_WORK"' EXIT

# Parse manifest purely as data (JSON or legacy env via Python regex/shlex — NEVER bash source)
# and detect user-modified managed files via SHA-256 comparison.
python3 - "$MANIFEST_JSON" "$LEGACY_MANIFEST_ENV" "$KEEP_SHARED" "$TMP_WORK" <<'PYEOF'
import hashlib, json, os, re, shlex, sys
from pathlib import Path

manifest_json = Path(sys.argv[1])
legacy_env = Path(sys.argv[2])
keep_shared = sys.argv[3] == "1"
out_dir = Path(sys.argv[4])
home = Path(os.environ["HOME"])

default_shared = {
    ".config/kitty",
    ".config/btop",
    ".config/cava",
    ".config/fastfetch",
    ".config/starship.toml",
    ".config/brave-flags.conf",
    ".config/fcitx5",
    ".zshrc",
}

def parse_legacy_env(path: Path) -> dict:
    data = {"backup_dir": "", "backup_items": [], "created_items": [], "shared_items": list(default_shared), "installed_hashes": {}}
    text = path.read_text(errors="replace")
    m = re.search(r"^BACKUP_DIR=(.*)$", text, re.MULTILINE)
    if m:
        toks = shlex.split(m.group(1))
        data["backup_dir"] = toks[0] if toks else ""
    for key in ("BACKUP_ITEMS", "CREATED_ITEMS"):
        m = re.search(rf"^{key}=\((.*)\)$", text, re.MULTILINE)
        if m:
            data[key.lower()] = shlex.split(m.group(1))
    return data

has_manifest = False
data = {"backup_dir": "", "backup_items": [], "created_items": [], "shared_items": list(default_shared), "installed_hashes": {}}

if manifest_json.is_file():
    data = json.loads(manifest_json.read_text())
    has_manifest = True
elif legacy_env.is_file():
    data = parse_legacy_env(legacy_env)
    has_manifest = True

shared_set = set(data.get("shared_items") or default_shared)

def is_shared_path(rel: str) -> bool:
    for s in shared_set:
        if rel == s or rel.startswith(s + "/"):
            return True
    return False

backup_items = list(data.get("backup_items", []))
created_items = list(data.get("created_items", []))
skipped_shared = []

if keep_shared:
    filtered_backup = []
    for item in backup_items:
        if is_shared_path(item):
            skipped_shared.append(item)
        else:
            filtered_backup.append(item)
    filtered_created = []
    for item in created_items:
        if is_shared_path(item):
            skipped_shared.append(item)
        else:
            filtered_created.append(item)
    backup_items = filtered_backup
    created_items = filtered_created

def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

modified_files = []
hashes = data.get("installed_hashes") or {}
for rel, expected in sorted(hashes.items()):
    if keep_shared and is_shared_path(rel):
        continue
    p = home / rel
    if p.is_file() and not p.is_symlink():
        try:
            if sha256_file(p) != expected:
                modified_files.append(rel)
        except OSError:
            pass

(out_dir / "has_manifest.txt").write_text("1" if has_manifest else "0")
(out_dir / "backup_dir.txt").write_text(str(data.get("backup_dir") or ""))
(out_dir / "backup_items.txt").write_text("\n".join(backup_items) + ("\n" if backup_items else ""))
(out_dir / "created_items.txt").write_text("\n".join(created_items) + ("\n" if created_items else ""))
(out_dir / "skipped_shared.txt").write_text("\n".join(skipped_shared) + ("\n" if skipped_shared else ""))
(out_dir / "modified_files.txt").write_text("\n".join(modified_files) + ("\n" if modified_files else ""))
PYEOF

HAS_MANIFEST="$(cat "$TMP_WORK/has_manifest.txt")"
BACKUP_DIR="$(cat "$TMP_WORK/backup_dir.txt")"
mapfile -t BACKUP_ITEMS < "$TMP_WORK/backup_items.txt"
mapfile -t CREATED_ITEMS < "$TMP_WORK/created_items.txt"
mapfile -t SKIPPED_SHARED < "$TMP_WORK/skipped_shared.txt"
mapfile -t MODIFIED_FILES < "$TMP_WORK/modified_files.txt"

SYSTEM_FILES=()
[[ -e "$SESSION_DIR/hyprland-lilzieus.desktop" || -L "$SESSION_DIR/hyprland-lilzieus.desktop" ]] && SYSTEM_FILES+=("$SESSION_DIR/hyprland-lilzieus.desktop")
if [[ "$NO_SUDO" -eq 0 ]]; then
    [[ -e /usr/local/bin/quickshell || -L /usr/local/bin/quickshell ]] && SYSTEM_FILES+=(/usr/local/bin/quickshell)
    [[ -e /usr/local/bin/qs || -L /usr/local/bin/qs ]] && SYSTEM_FILES+=(/usr/local/bin/qs)
fi

echo "Gỡ cài đặt Hyprland lilzieus$([[ "$DRY_RUN" -eq 1 ]] && echo " [DRY RUN]")..."
if [[ "$HAS_MANIFEST" -eq 1 ]]; then
    if [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
        echo "  Nguồn khôi phục backup gốc: $BACKUP_DIR"
    fi
elif [[ -n "$LEGACY_BACKUP" && -d "$LEGACY_BACKUP" ]]; then
    echo "  Phát hiện backup từ bản cài cũ: $LEGACY_BACKUP (sẽ tự khôi phục)."
else
    echo "  Cảnh báo: Không tìm thấy manifest backup. Config trước khi xóa sẽ được lưu dự phòng."
fi

if [[ "${#MODIFIED_FILES[@]}" -gt 0 ]]; then
    echo ""
    echo "  Phát hiện ${#MODIFIED_FILES[@]} file bạn đã tự chỉnh sau khi cài (qua đối chiếu SHA-256):"
    shown=0
    for mf in "${MODIFIED_FILES[@]}"; do
        [[ -n "$mf" ]] || continue
        echo "    * ~/$mf"
        shown=$((shown + 1))
        if [[ "$shown" -ge 15 && "${#MODIFIED_FILES[@]}" -gt 15 ]]; then
            echo "    ... và $(( ${#MODIFIED_FILES[@]} - shown )) file khác"
            break
        fi
    done
    if [[ "$PURGE" -eq 1 ]]; then
        echo "  CẢNH BÁO (--purge): Bản lưu dự phòng sẽ KHÔNG được giữ lại!"
    else
        echo "  Tất cả các file trên sẽ được sao lưu dự phòng vào ~/.local/share/lilzieus-backups/pre-uninstall-* trước khi gỡ."
    fi
fi

if [[ "$KEEP_SHARED" -eq 1 ]]; then
    echo "  [--keep-shared] Giữ nguyên các config dùng chung (.zshrc, kitty, btop, cava, fastfetch, starship, brave-flags, fcitx5)."
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
    echo ""
    echo "=== Kế hoạch gỡ (DRY RUN — không có file nào bị sửa/xóa) ==="
    echo "  Hệ thống/GDM cần gỡ: ${#SYSTEM_FILES[@]} file${SYSTEM_FILES:+ (${SYSTEM_FILES[*]})}"
    echo "  User binaries/assets: ~/.local/opt/hyprland-0.57.2, ~/.local/bin/{quickshell,qs,awww*,hypridle,hyprsunset,matugen,mpvpaper*,hyprland-0.57.2,cmatrix}, ~/.local/share/{lilzieus-session,fonts/lilzieus,icons/Lilzieus-Obsidian}, ~/.cache/lilzieus"
    if [[ "$HAS_MANIFEST" -eq 1 ]]; then
        echo "  Sẽ khôi phục từ backup (${#BACKUP_ITEMS[@]} mục):"
        for rel in "${BACKUP_ITEMS[@]}"; do
            [[ -n "$rel" ]] && echo "    [restore] ~/$rel"
        done
        echo "  Sẽ gỡ các mục được tạo mới khi cài (${#CREATED_ITEMS[@]} mục):"
        for rel in "${CREATED_ITEMS[@]}"; do
            [[ -n "$rel" ]] && echo "    [remove]  ~/$rel"
        done
        if [[ "${#SKIPPED_SHARED[@]}" -gt 0 ]]; then
            echo "  Giữ nguyên (--keep-shared):"
            for rel in "${SKIPPED_SHARED[@]}"; do
                [[ -n "$rel" ]] && echo "    [keep]    ~/$rel"
            done
        fi
    fi
    if [[ "$PURGE" -eq 1 ]]; then
        echo "  [--purge] Sẽ xóa sạch thư mục backup: ~/.local/share/lilzieus-backups"
    fi
    echo "=== Kết thúc DRY RUN ==="
    exit 0
fi

if [[ "$ASSUME_YES" -eq 0 ]]; then
    echo ""
    read -r -p "Xác nhận gỡ? [y/N] " ans
    [[ "${ans,,}" == "y" ]] || exit 0
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
SAFETY_DIR="$HOME/.local/share/lilzieus-backups/pre-uninstall-$STAMP"
archived_any=0

archive_before_remove() {
    [[ "$PURGE" -eq 1 ]] && return 0
    local rel="$1"
    local abs="$HOME/$rel"
    if [[ -e "$abs" || -L "$abs" ]]; then
        mkdir -p "$(dirname "$SAFETY_DIR/home/$rel")"
        cp -a "$abs" "$SAFETY_DIR/home/$rel"
        archived_any=1
    fi
}

if [[ "$SKIP_SYSTEMCTL" -eq 0 ]]; then
    systemctl --user disable --now wallpaper-random.timer >/dev/null 2>&1 || true
fi

if [[ "${#SYSTEM_FILES[@]}" -gt 0 ]]; then
    run_privileged rm -f "${SYSTEM_FILES[@]}"
fi

rm -rf "$HOME/.local/opt/hyprland-0.57.2" \
       "$HOME/.local/share/lilzieus-session" \
       "$HOME/.local/share/fonts/lilzieus" \
       "$HOME/.local/share/icons/Lilzieus-Obsidian" \
       "$HOME/.local/share/icons/Lilzieus-Obsidian-A" \
       "$HOME/.local/share/icons/Lilzieus-Obsidian-B" \
       "$HOME/.local/share/icons/lilzieus-icons-a" \
       "$HOME/.local/share/icons/lilzieus-icons-b" \
       "$HOME/.cache/lilzieus"

rm -f "$HOME/.icons/Lilzieus-Obsidian"

for b in quickshell qs awww awww-daemon hypridle hyprsunset matugen mpvpaper mpvpaper-holder hyprland-0.57.2 brave-browser-stable cmatrix; do
    rm -f "$HOME/.local/bin/$b"
done

# Restore / clean managed configs safely
if [[ "$HAS_MANIFEST" -eq 1 ]]; then
    for rel in "${BACKUP_ITEMS[@]}"; do
        [[ -n "$rel" ]] || continue
        archive_before_remove "$rel"
        rm -rf "${HOME:?}/$rel"
        if [[ -n "$BACKUP_DIR" && ( -e "$BACKUP_DIR/home/$rel" || -L "$BACKUP_DIR/home/$rel" ) ]]; then
            mkdir -p "$(dirname "$HOME/$rel")"
            cp -a "$BACKUP_DIR/home/$rel" "$HOME/$rel"
            echo "  Khôi phục: ~/$rel"
        fi
    done

    for rel in "${CREATED_ITEMS[@]}"; do
        [[ -n "$rel" ]] || continue
        archive_before_remove "$rel"
        rm -rf "${HOME:?}/$rel"
    done
else
    # Legacy uninstall path (no manifest from v1.0): archive everything first, then restore legacy backup if found
    rm -f "$HOME/.config/systemd/user/wallpaper-random.service" \
          "$HOME/.config/systemd/user/wallpaper-random.timer"
    rm -rf "$HOME/.config/systemd/user/hyprpolkitagent.service.d"

    legacy_list=(
        .config/hypr .config/quickshell .config/rofi .config/lilzieus .config/matugen
        .config/xdg-desktop-portal/hyprland-portals.conf
    )
    if [[ "$KEEP_SHARED" -eq 0 ]]; then
        legacy_list+=(
            .config/kitty .config/btop .config/cava .config/fastfetch
            .config/brave-flags.conf .config/starship.toml .zshrc
        )
    fi
    for rel in "${legacy_list[@]}"; do
        archive_before_remove "$rel"
    done

    for d in hypr quickshell lilzieus; do
        rm -rf "$HOME/.config/$d"
    done
    rm -f "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"

    if [[ -n "$LEGACY_BACKUP" && -d "$LEGACY_BACKUP" ]]; then
        restore_dirs=(hypr quickshell rofi lilzieus matugen)
        [[ "$KEEP_SHARED" -eq 0 ]] && restore_dirs+=(kitty btop cava fastfetch)
        for d in "${restore_dirs[@]}"; do
            if [[ -e "$LEGACY_BACKUP/$d" || -L "$LEGACY_BACKUP/$d" ]]; then
                rm -rf "$HOME/.config/$d"
                cp -a "$LEGACY_BACKUP/$d" "$HOME/.config/$d"
                echo "  Khôi phục: ~/.config/$d"
            fi
        done
        if [[ "$KEEP_SHARED" -eq 0 ]]; then
            for f in brave-flags.conf starship.toml; do
                if [[ -e "$LEGACY_BACKUP/$f" || -L "$LEGACY_BACKUP/$f" ]]; then
                    rm -f "$HOME/.config/$f"
                    cp -a "$LEGACY_BACKUP/$f" "$HOME/.config/$f"
                    echo "  Khôi phục: ~/.config/$f"
                fi
            done
            if [[ -e "$LEGACY_BACKUP/.zshrc" || -L "$LEGACY_BACKUP/.zshrc" ]]; then
                rm -f "$HOME/.zshrc"
                cp -a "$LEGACY_BACKUP/.zshrc" "$HOME/.zshrc"
                echo "  Khôi phục: ~/.zshrc"
            fi
        fi
    fi
fi

# Ensure systemd user units added by older v1.1 manifest (not yet tracked in manifest) are also cleaned
for su in \
    ".config/systemd/user/wallpaper-random.service" \
    ".config/systemd/user/wallpaper-random.timer" \
    ".config/systemd/user/hyprpolkitagent.service.d"; do
    if [[ -e "$HOME/$su" ]] && grep -rqs "lilzieus\|wallpaper-random" "$HOME/$su" 2>/dev/null; then
        rm -rf "${HOME:?}/$su"
    fi
done

# Clean dangling cursor index.theme pointing to deleted Lilzieus-Obsidian if not restored to another theme
for idx in "$HOME/.icons/default/index.theme" "$HOME/.local/share/icons/default/index.theme"; do
    if [[ -f "$idx" ]] && grep -q "Lilzieus-Obsidian" "$idx" 2>/dev/null; then
        rm -f "$idx"
        rmdir "$(dirname "$idx")" 2>/dev/null || true
        echo "  Đã gỡ cấu hình con trỏ mặc định trỏ tới Lilzieus-Obsidian: $idx"
    fi
done

rm -rf "$HOME/.local/state/lilzieus"

if [[ "$PURGE" -eq 1 ]]; then
    rm -rf "$HOME/.local/share/lilzieus-backups"
    echo "  [--purge] Đã xóa toàn bộ thư mục backup ~/.local/share/lilzieus-backups."
fi

if [[ "$SKIP_SYSTEMCTL" -eq 0 ]]; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
fi
fc-cache -f >/dev/null 2>&1 || true

echo ""
echo "Đã gỡ xong Hyprland lilzieus."
if [[ "$archived_any" -eq 1 ]]; then
    echo "Bản sao lưu phòng hờ các file bạn đã chỉnh trước khi gỡ nằm tại:"
    echo "  $SAFETY_DIR"
fi
