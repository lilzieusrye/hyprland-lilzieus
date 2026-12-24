#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    echo "Lỗi: Đừng chạy bằng sudo trực tiếp. Hãy chạy: ./uninstall.sh"
    exit 1
fi

CURRENT_USER="${USER:-$(id -un)}"
if [[ -z "${HOME:-}" ]]; then
    HOME="$(getent passwd "$(id -u)" | cut -d: -f6)"
    export HOME
fi

SESSION_DIR="${LILZIEUS_SESSION_DIR:-/usr/share/wayland-sessions}"
NO_SUDO="${LILZIEUS_NO_SUDO:-0}"
SKIP_SYSTEMCTL="${LILZIEUS_SKIP_SYSTEMCTL:-0}"

FORCE=0
DRY_RUN=0
ASSUME_YES=0
KEEP_SHARED=0
KEEP_GROUPS=0
PURGE=0
RECOVER_ONLY=0

usage() {
    cat <<'EOF'
Sử dụng: ./uninstall.sh [tùy chọn]

Tùy chọn:
  --dry-run        Xem trước những gì sẽ gỡ, khôi phục và danh sách file bạn đã tự chỉnh (không sửa máy)
  -y, --yes        Gỡ tự động không hỏi xác nhận
  --keep-shared    Chỉ gỡ phần của Hyprland/Quickshell, giữ nguyên config dùng chung (.zshrc, kitty, starship, btop, cava, fastfetch, brave-flags, fcitx5)
  --keep-groups    Giữ nguyên quyền nhóm i2c/video ngay cả khi installer là bên đã thêm
  --recover        Chỉ rollback phiên cài đặt bị gián đoạn (install-transaction.json) — an toàn khi chạy lặp nhiều lần (idempotent)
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
        --keep-groups) KEEP_GROUPS=1; shift ;;
        --recover)     RECOVER_ONLY=1; shift ;;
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

STATE_DIR="$HOME/.local/state/lilzieus"
MANIFEST_JSON="$STATE_DIR/install-manifest.json"
LEGACY_MANIFEST_ENV="$STATE_DIR/install-manifest.env"
TX_FILE="$STATE_DIR/install-transaction.json"
SESSION_CFG_DIR="$HOME/.local/share/lilzieus-session/config"

# Preserve any real (non-symlink, non-GTK) app configs written into XDG_CONFIG_HOME
# (~/.local/share/lilzieus-session/config) before removing lilzieus-session.
# - Moves to ~/.config/<name> if absent there.
# - If ~/.config/<name> already exists, moves to ~/.config/<name>.lilzieus-session-<stamp>
#   (and copies to $1/session-config/<name> when an archive dir is provided) so zero data
#   is ever lost, even under --purge.
preserve_session_app_configs() {
    local archive_root="${1:-}"
    local tag_stamp="${2:-}"
    if [[ -z "$tag_stamp" ]]; then
        tag_stamp="$(date +%Y%m%d-%H%M%S)"
    fi
    [[ -d "$SESSION_CFG_DIR" ]] || return 0

    local entry name target fallback idx
    mkdir -p "$HOME/.config"
    for entry in "$SESSION_CFG_DIR"/* "$SESSION_CFG_DIR"/.[!.]* "$SESSION_CFG_DIR"/..?*; do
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
            echo "  Bảo toàn dữ liệu ứng dụng: ~/.local/share/lilzieus-session/config/$name -> ~/.config/$name"
        else
            fallback="$HOME/.config/${name}.lilzieus-session-${tag_stamp}"
            idx=1
            while [[ -e "$fallback" || -L "$fallback" ]]; do
                fallback="$HOME/.config/${name}.lilzieus-session-${tag_stamp}-${idx}"
                idx=$((idx + 1))
            done
            mv "$entry" "$fallback"
            echo "  Bảo toàn dữ liệu ứng dụng (tránh đè ~/.config/$name): -> ${fallback#"$HOME"/}"
        fi
    done
}

collect_session_app_configs() {
    SESSION_APP_CONFIGS=()
    [[ -d "$SESSION_CFG_DIR" ]] || return 0
    local entry name
    for entry in "$SESSION_CFG_DIR"/* "$SESSION_CFG_DIR"/.[!.]* "$SESSION_CFG_DIR"/..?*; do
        [[ -e "$entry" || -L "$entry" ]] || continue
        [[ -L "$entry" ]] && continue
        name="$(basename "$entry")"
        case "$name" in
            gtk-3.0|gtk-4.0) continue ;;
        esac
        SESSION_APP_CONFIGS+=("$name")
    done
}

# Idempotent recovery for interrupted installations (e.g., SIGKILL / power loss)
rollback_transaction_file() {
    local tx_path="$1"
    local tx_bdir tx_is_upgrade tx_prev_manifest
    local home_bak_log home_new_log sudo_bak_log sudo_new_log

    tx_bdir="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("backup_dir",""))' "$tx_path" 2>/dev/null || true)"
    tx_is_upgrade="$(python3 -c 'import json,sys; print("1" if json.load(open(sys.argv[1])).get("is_upgrade") else "0")' "$tx_path" 2>/dev/null || echo "0")"
    tx_prev_manifest="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("prev_manifest_snapshot",""))' "$tx_path" 2>/dev/null || true)"
    home_bak_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("home_backup_log",""))' "$tx_path" 2>/dev/null || true)"
    home_new_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("home_created_log",""))' "$tx_path" 2>/dev/null || true)"
    sudo_bak_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("sudo_backup_log",""))' "$tx_path" 2>/dev/null || true)"
    sudo_new_log="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("sudo_created_log",""))' "$tx_path" 2>/dev/null || true)"

    if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "=== DRY RUN: Rollback phiên cài đặt bị gián đoạn ($tx_path) ==="
        if [[ -n "$home_bak_log" && -f "$home_bak_log" ]]; then
            while IFS= read -r rel; do
                [[ -n "$rel" ]] && echo "  [restore] ~/$rel"
            done < <(awk '!seen[$0]++' "$home_bak_log")
        fi
        if [[ -n "$home_new_log" && -f "$home_new_log" ]]; then
            while IFS= read -r rel; do
                [[ -n "$rel" ]] && echo "  [remove]  ~/$rel"
            done < <(awk '!seen[$0]++' "$home_new_log")
        fi
        if [[ -n "$sudo_bak_log" && -f "$sudo_bak_log" ]]; then
            while IFS= read -r abs; do
                [[ -n "$abs" ]] && echo "  [restore-sys] $abs"
            done < <(awk '!seen[$0]++' "$sudo_bak_log")
        fi
        if [[ -n "$sudo_new_log" && -f "$sudo_new_log" ]]; then
            while IFS= read -r abs; do
                [[ -n "$abs" ]] && echo "  [remove-sys]  $abs"
            done < <(awk '!seen[$0]++' "$sudo_new_log")
        fi
        echo "=== Kết thúc DRY RUN ==="
        return 0
    fi

    if [[ -n "$home_bak_log" && -f "$home_bak_log" ]]; then
        local rel
        while IFS= read -r rel; do
            [[ -n "$rel" ]] || continue
            if [[ -n "$tx_bdir" && ( -e "$tx_bdir/home/$rel" || -L "$tx_bdir/home/$rel" ) ]]; then
                rm -rf "${HOME:?}/$rel"
                mkdir -p "$(dirname "$HOME/$rel")"
                cp -a "$tx_bdir/home/$rel" "$HOME/$rel"
                echo "  [recover] Khôi phục: ~/$rel"
            fi
        done < <(awk '!seen[$0]++' "$home_bak_log")
    fi

    if [[ -n "$home_new_log" && -f "$home_new_log" ]]; then
        local rel
        while IFS= read -r rel; do
            [[ -n "$rel" ]] || continue
            if [[ "$rel" == ".local/share/lilzieus-session" ]]; then
                preserve_session_app_configs "$tx_bdir"
            fi
            if [[ -e "$HOME/$rel" || -L "$HOME/$rel" ]]; then
                rm -rf "${HOME:?}/$rel"
                echo "  [recover] Xóa mục tạo dở: ~/$rel"
            fi
        done < <(awk '!seen[$0]++' "$home_new_log")
    fi

    if [[ -n "$sudo_bak_log" && -f "$sudo_bak_log" ]]; then
        local abs rel_sys
        while IFS= read -r abs; do
            [[ -n "$abs" ]] || continue
            rel_sys="${abs#/}"
            if [[ -n "$tx_bdir" && ( -e "$tx_bdir/system/$rel_sys" || -L "$tx_bdir/system/$rel_sys" ) ]]; then
                run_privileged mkdir -p "$(dirname "$abs")"
                run_privileged cp -a "$tx_bdir/system/$rel_sys" "$abs"
                echo "  [recover] Khôi phục file hệ thống: $abs"
            fi
        done < <(awk '!seen[$0]++' "$sudo_bak_log")
    fi

    if [[ -n "$sudo_new_log" && -f "$sudo_new_log" ]]; then
        local abs
        while IFS= read -r abs; do
            [[ -n "$abs" ]] || continue
            if [[ -e "$abs" || -L "$abs" ]]; then
                run_privileged rm -f "$abs"
                echo "  [recover] Xóa file hệ thống tạo dở: $abs"
            fi
        done < <(awk '!seen[$0]++' "$sudo_new_log")
    fi

    if [[ "$tx_is_upgrade" -eq 1 && -n "$tx_prev_manifest" && -f "$tx_prev_manifest" ]]; then
        mkdir -p "$(dirname "$MANIFEST_JSON")"
        cp -a "$tx_prev_manifest" "$MANIFEST_JSON"
    elif [[ "$tx_is_upgrade" -eq 0 ]]; then
        rm -f "$MANIFEST_JSON"
    fi

    python3 - "$tx_path" <<'PYEOF'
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

    if [[ "$SKIP_SYSTEMCTL" -eq 0 ]]; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
    fi
}

# Check for interrupted transaction first
TX_STATUS=""
if [[ -f "$TX_FILE" ]]; then
    TX_STATUS="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$TX_FILE" 2>/dev/null || true)"
fi

if [[ "$RECOVER_ONLY" -eq 1 ]]; then
    if [[ ! -f "$TX_FILE" ]]; then
        echo "Không có phiên cài đặt dở dang nào cần khôi phục (trạng thái sạch)."
        exit 0
    fi
    if [[ "$TX_STATUS" == "rolled_back" ]]; then
        echo "Phiên cài đặt dở dang trước đó đã được rollback xong từ trước (idempotent — không cần thao tác thêm)."
        exit 0
    fi
    if [[ "$TX_STATUS" != "installing" && "$TX_STATUS" != "failed" ]]; then
        echo "Transaction hiện có trạng thái '$TX_STATUS' — không cần rollback."
        exit 0
    fi
    if [[ "$DRY_RUN" -eq 0 && "$ASSUME_YES" -eq 0 ]]; then
        read -r -p "Phát hiện phiên cài đặt bị gián đoạn (status=$TX_STATUS). Rollback ngay? [y/N] " ans
        [[ "${ans,,}" == "y" ]] || exit 0
    fi
    rollback_transaction_file "$TX_FILE"
    [[ "$DRY_RUN" -eq 1 ]] || echo "Đã rollback xong phiên cài đặt bị gián đoạn."
    exit 0
fi

if [[ "$TX_STATUS" == "installing" || "$TX_STATUS" == "failed" ]]; then
    echo "Phát hiện phiên cài đặt trước đó bị gián đoạn giữa chừng (status=$TX_STATUS, file: $TX_FILE)."
    if [[ "$DRY_RUN" -eq 1 ]]; then
        rollback_transaction_file "$TX_FILE"
        exit 0
    fi
    if [[ "$ASSUME_YES" -eq 0 ]]; then
        read -r -p "Tự động rollback phiên cài đặt dở dang này về trạng thái trước khi cài? [y/N] " ans
        [[ "${ans,,}" == "y" ]] || exit 0
    fi
    rollback_transaction_file "$TX_FILE"
    echo "Đã khôi phục hoàn tất từ phiên cài đặt bị gián đoạn."
    exit 0
fi

# Collect legacy v1.0 backup directories safely (NUL-delimited, handles spaces/special chars).
# Policy: pick the EARLIEST timestamp (first element after ascending sort) so that if a user
# ran legacy v1.0 install.sh multiple times, we still restore their ORIGINAL pre-first-install
# configs rather than restoring Lilzieus configs captured during a subsequent re-install.
LEGACY_BACKUPS=()
while IFS= read -r -d '' d; do
    LEGACY_BACKUPS+=("$d")
done < <(find "$HOME" -maxdepth 1 -type d -name '.config-backup-lilzieus-*' -print0 2>/dev/null | sort -z)
LEGACY_BACKUP=""
if [[ "${#LEGACY_BACKUPS[@]}" -gt 0 ]]; then
    LEGACY_BACKUP="${LEGACY_BACKUPS[0]}"
fi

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

# Parse manifest purely as data (JSON v2/v3 or legacy v1 env via Python regex/shlex — NEVER bash source)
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
    data = {
        "schema_version": 1,
        "backup_dir": "",
        "backup_items": [],
        "created_items": [],
        "shared_items": list(default_shared),
        "cache_dirs": [".cache/lilzieus"],
        "sudo_managed": [],
        "sudo_installed": [],
        "system_changes": {},
        "installed_hashes": {},
    }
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
schema_version = 0
data = {
    "schema_version": 0,
    "backup_dir": "",
    "backup_items": [],
    "created_items": [],
    "shared_items": list(default_shared),
    "cache_dirs": [".cache/lilzieus"],
    "sudo_managed": [],
    "sudo_installed": [],
    "system_changes": {},
    "installed_hashes": {},
}

if manifest_json.is_file():
    data = json.loads(manifest_json.read_text())
    has_manifest = True
    schema_version = int(data.get("schema_version", 2))
elif legacy_env.is_file():
    data = parse_legacy_env(legacy_env)
    has_manifest = True
    schema_version = 1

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

# Sudo-managed entries: "<restore|remove>\t<abs_path>\t<backup_path>"
sudo_ops = []
sudo_managed = data.get("sudo_managed") or []
if sudo_managed:
    for entry in sudo_managed:
        if not isinstance(entry, dict) or not entry.get("path"):
            continue
        op = "restore" if entry.get("existed_before") else "remove"
        sudo_ops.append(f"{op}\t{entry['path']}\t{entry.get('backup_path') or ''}")
else:
    for p in data.get("sudo_installed") or []:
        if p:
            sudo_ops.append(f"remove\t{p}\t")

sys_changes = data.get("system_changes") or {}
groups_before = set(sys_changes.get("groups_before") or [])
groups_added = [g for g in (sys_changes.get("groups_added") or []) if g and g not in groups_before]
apt_newly = list(sys_changes.get("apt_newly_installed") or [])
cache_dirs = list(data.get("cache_dirs") or [".cache/lilzieus"])
upgrade_backups = list(data.get("upgrade_backups") or [])

def write_list(name: str, items: list[str]) -> None:
    (out_dir / name).write_text("\n".join(items) + ("\n" if items else ""))

(out_dir / "has_manifest.txt").write_text("1" if has_manifest else "0")
(out_dir / "schema_version.txt").write_text(str(schema_version))
(out_dir / "backup_dir.txt").write_text(str(data.get("backup_dir") or ""))
(out_dir / "upgrade_count.txt").write_text(str(len(upgrade_backups)))
write_list("backup_items.txt", backup_items)
write_list("created_items.txt", created_items)
write_list("skipped_shared.txt", skipped_shared)
write_list("modified_files.txt", modified_files)
write_list("sudo_ops.txt", sudo_ops)
write_list("cache_dirs.txt", cache_dirs)
write_list("groups_added.txt", groups_added)
write_list("apt_newly.txt", apt_newly)
PYEOF

HAS_MANIFEST="$(cat "$TMP_WORK/has_manifest.txt")"
SCHEMA_VERSION="$(cat "$TMP_WORK/schema_version.txt")"
BACKUP_DIR="$(cat "$TMP_WORK/backup_dir.txt")"
UPGRADE_COUNT="$(cat "$TMP_WORK/upgrade_count.txt")"
mapfile -t BACKUP_ITEMS < "$TMP_WORK/backup_items.txt"
mapfile -t CREATED_ITEMS < "$TMP_WORK/created_items.txt"
mapfile -t SKIPPED_SHARED < "$TMP_WORK/skipped_shared.txt"
mapfile -t MODIFIED_FILES < "$TMP_WORK/modified_files.txt"
mapfile -t SUDO_OPS < "$TMP_WORK/sudo_ops.txt"
mapfile -t CACHE_DIRS < "$TMP_WORK/cache_dirs.txt"
mapfile -t GROUPS_ADDED < "$TMP_WORK/groups_added.txt"
mapfile -t APT_NEWLY < "$TMP_WORK/apt_newly.txt"

# Determine active system operations (only touch files that actually exist or need restoring)
ACTIVE_SUDO_OPS=()
if [[ "$HAS_MANIFEST" -eq 1 && "$SCHEMA_VERSION" -ge 3 ]]; then
    for line in "${SUDO_OPS[@]}"; do
        [[ -n "$line" ]] || continue
        IFS=$'\t' read -r op abs bpath <<< "$line"
        if [[ "$op" == "restore" && -n "$bpath" && ( -e "$bpath" || -L "$bpath" ) ]]; then
            ACTIVE_SUDO_OPS+=("$line")
        elif [[ "$op" == "remove" && ( -e "$abs" || -L "$abs" ) ]]; then
            ACTIVE_SUDO_OPS+=("$line")
        fi
    done
else
    # Legacy v1/v2 or no-manifest system file list
    if [[ -e "$SESSION_DIR/hyprland-lilzieus.desktop" || -L "$SESSION_DIR/hyprland-lilzieus.desktop" ]]; then
        ACTIVE_SUDO_OPS+=("remove"$'\t'"$SESSION_DIR/hyprland-lilzieus.desktop"$'\t')
    fi
    if [[ "$NO_SUDO" -eq 0 ]]; then
        # Only remove /usr/local/bin/quickshell in legacy v1/no-manifest mode
        if [[ "$HAS_MANIFEST" -eq 0 || "$SCHEMA_VERSION" -le 1 ]]; then
            [[ -e /usr/local/bin/quickshell || -L /usr/local/bin/quickshell ]] && ACTIVE_SUDO_OPS+=("remove"$'\t'"/usr/local/bin/quickshell"$'\t')
            [[ -e /usr/local/bin/qs || -L /usr/local/bin/qs ]] && ACTIVE_SUDO_OPS+=("remove"$'\t'"/usr/local/bin/qs"$'\t')
        fi
    fi
fi

# Determine groups eligible for safe reversion (only those added by installer AND currently still active)
REVERT_GROUPS=()
if [[ "$KEEP_GROUPS" -eq 0 && "${#GROUPS_ADDED[@]}" -gt 0 ]]; then
    cur_groups="$(id -nG "$CURRENT_USER" 2>/dev/null || true)"
    for grp in "${GROUPS_ADDED[@]}"; do
        [[ -n "$grp" ]] || continue
        if grep -qw "$grp" <<< "$cur_groups"; then
            REVERT_GROUPS+=("$grp")
        fi
    done
fi

SESSION_APP_CONFIGS=()
collect_session_app_configs

echo "Gỡ cài đặt Hyprland lilzieus$([[ "$DRY_RUN" -eq 1 ]] && echo " [DRY RUN]")..."
if [[ "$HAS_MANIFEST" -eq 1 ]]; then
    echo "  Manifest: schema v${SCHEMA_VERSION} (chính sách khôi phục: trạng thái trước lần cài đầu tiên)"
    if [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
        echo "  Nguồn khôi phục backup gốc: $BACKUP_DIR"
    fi
    if [[ "$UPGRADE_COUNT" -gt 0 ]]; then
        echo "  Lịch sử backup upgrade đang giữ: ${UPGRADE_COUNT} bản"
    fi
elif [[ -n "$LEGACY_BACKUP" && -d "$LEGACY_BACKUP" ]]; then
    echo "  Phát hiện backup từ bản cài v1.0 (chọn bản đầu tiên trước cài): $LEGACY_BACKUP"
    if [[ "${#LEGACY_BACKUPS[@]}" -gt 1 ]]; then
        echo "  (Tìm thấy ${#LEGACY_BACKUPS[@]} thư mục .config-backup-lilzieus-*; các bản khác giữ nguyên để bạn tự đối chiếu.)"
    fi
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
    echo "  File hệ thống/GDM (${#ACTIVE_SUDO_OPS[@]} mục):"
    for line in "${ACTIVE_SUDO_OPS[@]}"; do
        IFS=$'\t' read -r op abs bpath <<< "$line"
        echo "    [$op] $abs${bpath:+ <- $bpath}"
    done
    if [[ "$HAS_MANIFEST" -eq 1 ]]; then
        echo "  Sẽ khôi phục từ backup gốc (${#BACKUP_ITEMS[@]} mục — gồm cả binary/config có sẵn trước khi cài):"
        for rel in "${BACKUP_ITEMS[@]}"; do
            [[ -n "$rel" ]] && echo "    [restore] ~/$rel"
        done
        echo "  Sẽ gỡ các mục do installer tạo mới (${#CREATED_ITEMS[@]} mục):"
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
    if [[ "${#SESSION_APP_CONFIGS[@]}" -gt 0 ]]; then
        echo "  Dữ liệu ứng dụng tạo trong session sẽ được chuyển về ~/.config (${#SESSION_APP_CONFIGS[@]} mục — KHÔNG bị xóa):"
        for app_cfg in "${SESSION_APP_CONFIGS[@]}"; do
            if [[ ! -e "$HOME/.config/$app_cfg" && ! -L "$HOME/.config/$app_cfg" ]]; then
                echo "    [migrate] ~/.local/share/lilzieus-session/config/$app_cfg -> ~/.config/$app_cfg"
            else
                echo "    [migrate] ~/.local/share/lilzieus-session/config/$app_cfg -> ~/.config/${app_cfg}.lilzieus-session-*"
            fi
        done
    fi
    if [[ "${#REVERT_GROUPS[@]}" -gt 0 ]]; then
        echo "  Nhóm hệ thống installer đã thêm sẽ hoàn nguyên: ${REVERT_GROUPS[*]}"
    fi
    if [[ "${#APT_NEWLY[@]}" -gt 0 ]]; then
        echo "  Gói APT cài mới (${#APT_NEWLY[@]} gói): GIỮ NGUYÊN (không tự purge để tránh ảnh hưởng ứng dụng khác)."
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
ARCHIVED_LIST=()

# Skip copying large non-editable binary/font/icon bundles into pre-uninstall safety archive
should_archive_safety() {
    local rel="$1"
    case "$rel" in
        .local/opt/*|.local/bin/*|.local/share/fonts/*|.local/share/icons/Lilzieus-Obsidian|.local/share/icons/Lilzieus-Obsidian/*|.local/share/lilzieus-session/dconf-profile|.local/share/lilzieus-session/config/gtk-3.0|.local/share/lilzieus-session/config/gtk-3.0/*|.local/share/lilzieus-session/config/gtk-4.0|.local/share/lilzieus-session/config/gtk-4.0/*|.icons/Lilzieus-Obsidian)
            return 1 ;;
        .local/share/lilzieus-session|.local/share/lilzieus-session/*)
            # App configs inside lilzieus-session/config are already migrated out by
            # preserve_session_app_configs before removal; remaining items are symlinks + GTK files.
            return 1 ;;
        *)
            return 0 ;;
    esac
}

archive_before_remove() {
    [[ "$PURGE" -eq 1 ]] && return 0
    local rel="$1"
    should_archive_safety "$rel" || return 0
    local abs="$HOME/$rel"
    if [[ -e "$abs" || -L "$abs" ]]; then
        mkdir -p "$(dirname "$SAFETY_DIR/home/$rel")"
        cp -a "$abs" "$SAFETY_DIR/home/$rel"
        ARCHIVED_LIST+=("$rel")
        archived_any=1
    fi
}

if [[ "$SKIP_SYSTEMCTL" -eq 0 ]]; then
    systemctl --user disable --now wallpaper-random.timer >/dev/null 2>&1 || true
fi

# Always rescue any real user/app profiles written under ~/.local/share/lilzieus-session/config
# BEFORE any manifest/legacy path removes ~/.local/share/lilzieus-session.
if [[ "$PURGE" -eq 0 ]]; then
    preserve_session_app_configs "$SAFETY_DIR" "$STAMP"
    if [[ -d "$SAFETY_DIR/session-config" ]]; then
        ARCHIVED_LIST+=("session-config")
        archived_any=1
    fi
else
    preserve_session_app_configs "" "$STAMP"
fi

# System/GDM files: restore if existed before install, otherwise remove
for line in "${ACTIVE_SUDO_OPS[@]}"; do
    [[ -n "$line" ]] || continue
    IFS=$'\t' read -r op abs bpath <<< "$line"
    if [[ "$op" == "restore" && -n "$bpath" && ( -e "$bpath" || -L "$bpath" ) ]]; then
        run_privileged mkdir -p "$(dirname "$abs")"
        run_privileged cp -a "$bpath" "$abs"
        echo "  Khôi phục file hệ thống: $abs"
    elif [[ "$op" == "remove" && ( -e "$abs" || -L "$abs" ) ]]; then
        run_privileged rm -f "$abs"
    fi
done

if [[ "$HAS_MANIFEST" -eq 1 && "$SCHEMA_VERSION" -ge 3 ]]; then
    # Schema v3+: manifest is the single source of truth for EVERY user file & binary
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

    for cdir in "${CACHE_DIRS[@]}"; do
        [[ -n "$cdir" ]] || continue
        rm -rf "${HOME:?}/$cdir"
    done
elif [[ "$HAS_MANIFEST" -eq 1 ]]; then
    # Legacy v1/v2 manifest: clean known binary/asset paths + restore/remove tracked config items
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

    # Clean systemd units installed by v1.1 before systemd tracking existed (only if owned by lilzieus)
    for su in \
        ".config/systemd/user/wallpaper-random.service" \
        ".config/systemd/user/wallpaper-random.timer" \
        ".config/systemd/user/hyprpolkitagent.service.d"; do
        if [[ -e "$HOME/$su" ]] && grep -rqs "lilzieus\|wallpaper-random" "$HOME/$su" 2>/dev/null; then
            rm -rf "${HOME:?}/$su"
        fi
    done
    rm -f "$STATE_DIR/state.json"
else
    # Legacy v1.0 uninstall path (no manifest): archive first, then restore earliest legacy backup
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
    for su in \
        ".config/systemd/user/wallpaper-random.service" \
        ".config/systemd/user/wallpaper-random.timer" \
        ".config/systemd/user/hyprpolkitagent.service.d"; do
        if [[ -e "$HOME/$su" ]] && grep -rqs "lilzieus\|wallpaper-random" "$HOME/$su" 2>/dev/null; then
            rm -rf "${HOME:?}/$su"
        fi
    done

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
    rm -f "$STATE_DIR/state.json"
fi

# Clean dangling cursor index.theme pointing to deleted Lilzieus-Obsidian if not restored to another theme
if [[ ! -d "$HOME/.local/share/icons/Lilzieus-Obsidian" ]]; then
    for idx in "$HOME/.icons/default/index.theme" "$HOME/.local/share/icons/default/index.theme"; do
        if [[ -f "$idx" ]] && grep -q "Lilzieus-Obsidian" "$idx" 2>/dev/null; then
            rm -f "$idx"
            rmdir "$(dirname "$idx")" 2>/dev/null || true
            echo "  Đã gỡ cấu hình con trỏ mặc định trỏ tới Lilzieus-Obsidian: $idx"
        fi
    done
fi

# Safely revert ONLY groups added by installer (and still active)
if [[ "${#REVERT_GROUPS[@]}" -gt 0 && "$NO_SUDO" -eq 0 ]]; then
    for grp in "${REVERT_GROUPS[@]}"; do
        if run_privileged gpasswd -d "$CURRENT_USER" "$grp" >/dev/null 2>&1; then
            echo "  Đã hoàn nguyên nhóm hệ thống installer đã thêm: $grp"
        fi
    done
fi

# Remove only installer metadata files in STATE_DIR; keep STATE_DIR if restored pre-existing files remain
rm -f "$MANIFEST_JSON" "$LEGACY_MANIFEST_ENV" "$TX_FILE" "$STATE_DIR/BUILD_MANIFEST.json"
rmdir "$STATE_DIR" 2>/dev/null || true

if [[ "$archived_any" -eq 1 && "$PURGE" -eq 0 ]]; then
    printf '%s\n' "${ARCHIVED_LIST[@]:-}" > "$TMP_WORK/archived.txt"
    python3 - "$SAFETY_DIR/metadata.json" "$STAMP" "$TMP_WORK/archived.txt" <<'PYEOF'
import json, sys
from pathlib import Path
items = [x for x in Path(sys.argv[3]).read_text().splitlines() if x]
meta = {
    "kind": "pre-uninstall",
    "timestamp": sys.argv[2],
    "archived_items": items,
}
Path(sys.argv[1]).write_text(json.dumps(meta, indent=2, ensure_ascii=False) + "\n")
PYEOF
fi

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
if [[ "${#APT_NEWLY[@]}" -gt 0 ]]; then
    echo "Lưu ý: ${#APT_NEWLY[@]} gói APT được cài trong quá trình cài đặt vẫn được giữ lại để không ảnh hưởng ứng dụng khác."
fi
if [[ "$archived_any" -eq 1 && "$PURGE" -eq 0 ]]; then
    echo "Bản sao lưu phòng hờ các file bạn đã chỉnh trước khi gỡ nằm tại:"
    echo "  $SAFETY_DIR"
fi
