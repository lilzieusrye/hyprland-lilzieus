#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    echo "Lỗi: Đừng chạy bằng sudo trực tiếp. Hãy chạy: ./uninstall.sh"
    exit 1
fi

echo "Gỡ cài đặt Hyprland lilzieus (không ảnh hưởng GNOME mặc định của Ubuntu)..."
read -r -p "Xác nhận gỡ? [y/N] " ans
[[ "${ans,,}" == "y" ]] || exit 0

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
       "$HOME/.local/state/lilzieus" \
       "$HOME/.cache/lilzieus"

rm -f "$HOME/.icons/Lilzieus-Obsidian"

for b in awww awww-daemon hypridle hyprsunset matugen mpvpaper mpvpaper-holder hyprland-0.57.2 brave-browser-stable cmatrix; do
    rm -f "$HOME/.local/bin/$b"
done

for d in hypr quickshell rofi kitty lilzieus; do
    rm -rf "$HOME/.config/$d"
done

rm -f "$HOME/.config/xdg-desktop-portal/hyprland-portals.conf" \
      "$HOME/.config/systemd/user/wallpaper-random.service" \
      "$HOME/.config/systemd/user/wallpaper-random.timer"
rm -rf "$HOME/.config/systemd/user/hyprpolkitagent.service.d"

systemctl --user daemon-reload >/dev/null 2>&1 || true
fc-cache -f >/dev/null 2>&1 || true

echo "Đã gỡ xong. Nếu trước đó có backup config cũ thì kiểm tra trong ~/.config-backup-lilzieus-*."
