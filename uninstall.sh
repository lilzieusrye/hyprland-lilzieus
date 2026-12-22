#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    echo "Lỗi: Đừng chạy bằng sudo trực tiếp. Hãy chạy: ./uninstall.sh"
    exit 1
fi

FORCE=0
if [[ "${1:-}" == "--force" ]]; then
    FORCE=1
fi

MANIFEST_FILE="$HOME/.local/state/lilzieus/install-manifest.env"
LEGACY_BACKUP="$(ls -1dt "$HOME"/.config-backup-lilzieus-* 2>/dev/null | tail -n 1 || true)"

is_installed=0
if [[ -f "$MANIFEST_FILE" \
   || -f /usr/share/wayland-sessions/hyprland-lilzieus.desktop \
   || -d "$HOME/.local/opt/hyprland-0.57.2" \
   || -d "$HOME/.local/share/lilzieus-session" ]]; then
    is_installed=1
fi

if [[ "$is_installed" -eq 0 && "$FORCE" -eq 0 ]]; then
    echo "Không phát hiện cài đặt Hyprland lilzieus trên máy này."
    echo "Dừng để tránh đụng vào config sẵn có của bạn (dùng --force nếu thực sự muốn ép gỡ)."
    exit 1
fi

echo "Gỡ cài đặt Hyprland lilzieus và khôi phục các file config đã backup..."
if [[ -f "$MANIFEST_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$MANIFEST_FILE"
    if [[ -n "${BACKUP_DIR:-}" && -d "${BACKUP_DIR:-}" ]]; then
        echo "  Sẽ khôi phục backup gốc từ: $BACKUP_DIR"
    fi
elif [[ -n "$LEGACY_BACKUP" && -d "$LEGACY_BACKUP" ]]; then
    echo "  Phát hiện backup từ bản cài cũ: $LEGACY_BACKUP (sẽ tự khôi phục)."
else
    echo "  Cảnh báo: Không tìm thấy manifest backup. Mọi config trước khi xóa sẽ được lưu dự phòng."
fi

read -r -p "Xác nhận gỡ? [y/N] " ans
[[ "${ans,,}" == "y" ]] || exit 0

STAMP="$(date +%Y%m%d-%H%M%S)"
SAFETY_DIR="$HOME/.local/share/lilzieus-backups/pre-uninstall-$STAMP"
archived_any=0

archive_before_remove() {
    local rel="$1"
    local abs="$HOME/$rel"
    if [[ -e "$abs" || -L "$abs" ]]; then
        mkdir -p "$(dirname "$SAFETY_DIR/home/$rel")"
        cp -a "$abs" "$SAFETY_DIR/home/$rel"
        archived_any=1
    fi
}

systemctl --user disable --now wallpaper-random.timer >/dev/null 2>&1 || true

sudo rm -f /usr/share/wayland-sessions/hyprland-lilzieus.desktop \
           /usr/local/bin/qs \
           /usr/local/bin/quickshell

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

for b in awww awww-daemon hypridle hyprsunset matugen mpvpaper mpvpaper-holder hyprland-0.57.2 brave-browser-stable cmatrix; do
    rm -f "$HOME/.local/bin/$b"
done

rm -f "$HOME/.config/systemd/user/wallpaper-random.service" \
      "$HOME/.config/systemd/user/wallpaper-random.timer"
rm -rf "$HOME/.config/systemd/user/hyprpolkitagent.service.d"

# Restore / clean managed configs safely
if [[ -f "$MANIFEST_FILE" ]]; then
    for rel in "${BACKUP_ITEMS[@]:-}"; do
        [[ -n "$rel" ]] || continue
        archive_before_remove "$rel"
        rm -rf "$HOME/$rel"
        if [[ -n "${BACKUP_DIR:-}" && ( -e "$BACKUP_DIR/home/$rel" || -L "$BACKUP_DIR/home/$rel" ) ]]; then
            mkdir -p "$(dirname "$HOME/$rel")"
            cp -a "$BACKUP_DIR/home/$rel" "$HOME/$rel"
            echo "  Khôi phục: ~/$rel"
        fi
    done

    for rel in "${CREATED_ITEMS[@]:-}"; do
        [[ -n "$rel" ]] || continue
        archive_before_remove "$rel"
        rm -rf "$HOME/$rel"
    done
else
    # Legacy uninstall path (no manifest from v1.0): archive everything first, then restore legacy backup if found
    for rel in \
        .config/hypr .config/quickshell .config/rofi .config/kitty .config/lilzieus \
        .config/btop .config/cava .config/fastfetch .config/matugen \
        .config/brave-flags.conf .config/starship.toml \
        .config/xdg-desktop-portal/hyprland-portals.conf .zshrc; do
        archive_before_remove "$rel"
    done

    # Only remove Hyprland-owned configs automatically if no legacy backup exists; restore everything present in legacy backup
    for d in hypr quickshell lilzieus; do
        rm -rf "$HOME/.config/$d"
    done
    rm -f "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"

    if [[ -n "$LEGACY_BACKUP" && -d "$LEGACY_BACKUP" ]]; then
        for d in hypr quickshell rofi kitty lilzieus btop cava fastfetch matugen; do
            if [[ -e "$LEGACY_BACKUP/$d" || -L "$LEGACY_BACKUP/$d" ]]; then
                rm -rf "$HOME/.config/$d"
                cp -a "$LEGACY_BACKUP/$d" "$HOME/.config/$d"
                echo "  Khôi phục: ~/.config/$d"
            fi
        done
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

# Clean dangling cursor index.theme pointing to deleted Lilzieus-Obsidian if not restored to another theme
for idx in "$HOME/.icons/default/index.theme" "$HOME/.local/share/icons/default/index.theme"; do
    if [[ -f "$idx" ]] && grep -q "Lilzieus-Obsidian" "$idx" 2>/dev/null; then
        rm -f "$idx"
        rmdir "$(dirname "$idx")" 2>/dev/null || true
        echo "  Đã gỡ cấu hình con trỏ mặc định trỏ tới Lilzieus-Obsidian: $idx"
    fi
done

rm -rf "$HOME/.local/state/lilzieus"

systemctl --user daemon-reload >/dev/null 2>&1 || true
fc-cache -f >/dev/null 2>&1 || true

echo ""
echo "Đã gỡ xong Hyprland lilzieus."
if [[ "$archived_any" -eq 1 ]]; then
    echo "Bản sao lưu phòng hờ các file bạn đã chỉnh trước khi gỡ nằm tại:"
    echo "  $SAFETY_DIR"
fi
