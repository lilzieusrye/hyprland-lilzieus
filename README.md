# Hyprland lilzieus (0.57.2 + Quickshell) — Ubuntu 26.04

Gói cài đặt giao diện **Hyprland 0.57.2 + Quickshell** (kèm sẵn binary đã build cho **Ubuntu 26.04 x86_64**), tách riêng hoàn toàn khỏi GNOME mặc định của Ubuntu.

## Ảnh chụp hệ thống

![Desktop](assets/screenshots/desktop.png)

| Launcher | Settings | Side Panel |
| --- | --- | --- |
| ![Launcher](assets/screenshots/launcher.png) | ![Settings](assets/screenshots/settings.png) | ![Side Panel](assets/screenshots/sidepanel.png) |

## Cài đặt

```bash
git clone --depth 1 https://github.com/lilzieusrye/hyprland-lilzieus.git
cd hyprland-lilzieus
./install.sh
```

Sau khi cài xong:
1. **Log out** khỏi phiên Ubuntu hiện tại.
2. Ở màn hình đăng nhập GDM, bấm biểu tượng **bánh răng** góc dưới bên phải → chọn **`Hyprland lilzieus (0.57.2)`** → đăng nhập.

## Tính năng nổi bật

- **Dynamic Island ngang:** rê chuột vào cụm đồng hồ trên bar để thả xuống (rời chuột tự thu), gồm Lịch / Thời tiết, Quick Actions, Thông báo và **Live Synced Lyrics** (tự lấy lời từ `lrclib.net` + tự khớp intro MV YouTube qua SponsorBlock).
- **Dynamic Cursor (`dynamic-cursors.so` + `Lilzieus-Obsidian`):** con trỏ vector tự xoay theo hướng di chuyển, lắc để phóng to, và tự đổi màu crossfade mượt theo bảng màu hình nền (A/B slot không chớp Adwaita).
- **Night Light bằng `hyprsunset` & Smart Brightness (`ddcutil`):** chỉnh nhiệt độ màu CTM trực tiếp trong Hyprland không giật nháy, cùng điều chỉnh độ sáng thông minh tự phân biệt màn laptop (`brightnessctl`) và màn hình rời (`ddcutil` DDC/CI).
- **Screenshot Suite (`SUPER + SHIFT + S` / `ALT + \``):** chụp vùng / cửa sổ / màn hình, vẽ chú thích, ghim ảnh nổi (PinBoard), quay màn hình `wf-recorder` và xuất GIF.
- **Hover Wi-Fi & Bluetooth trên Bar:** rê chuột vào icon Wi-Fi / Bluetooth để xem danh sách mạng & thiết bị, bật/tắt nguồn và kết nối 1 chạm.
- **Audio Wave (Top / Bottom):** sóng nhạc stereo `cava` (0% CPU khi im lặng), chọn mép trên hoặc mép dưới trong **Settings → Dock & Wave**; ở mép trên tự làm mờ sau lưng các island của bar.
- **Built-in Scrolling Layout (`SUPER + SHIFT + L`):** chuyển nhanh giữa Dwindle và Scrolling layout kiểu Niri (`SUPER + [` / `]` chỉnh chiều rộng cột), kèm thao tác vuốt 3 ngón touchpad (ngang đổi workspace, lên/xuống mở Workspace Overview).
- **Game Passthrough (`SUPER + F1`):** công tắc thuần nhả 100% phím tắt desktop + tắt tạm `fcitx5`, `cava`, `mpvpaper` & `dynamic-cursors` để chơi game mượt ko delay.
- **Live Video Wallpapers + tự đồng bộ theme:** kèm sẵn **55 hình nền tĩnh + 19 live wallpaper `.mp4`** (`mpvpaper` VAAPI), tự tạm dừng khi dùng pin, mở fullscreen hoặc cửa sổ che kín, và tự đổi hình + đồng bộ màu mỗi 5 phút (`wallpaper-random.timer`).
- **Terminal & Shell đồng bộ:** `kitty` (Neovide cursor trail, powerline tabs), `zsh` + `starship` (Obsidian palette), `eza`, `fastfetch` hiển thị preview hình nền hiện tại, `btop` & `cava` & `cmatrix` pastel.

## Phím tắt chính

| Phím tắt | Chức năng |
| --- | --- |
| `SUPER + T` | Mở terminal (`kitty` + `zsh` + `starship`) |
| `SUPER + A` | Mở Quickshell Launcher (`APPS` / `CLIP` / `THEME`) |
| `SUPER + V` | Mở Clipboard History (có preview ảnh) |
| `SUPER + G` | Mở Workspace Overview toàn màn hình (hoặc vuốt 3 ngón lên) |
| `SUPER + SHIFT + S` / `ALT + \`` | Mở Screenshot Suite (Chụp / Vẽ / Ghim / Quay + GIF) |
| `SUPER + B` | Mở trình duyệt |
| `SUPER + D` | Mở quản lý file (`nautilus`) |
| `SUPER + R` / `SUPER + E` | Bật/ẩn ngăn kéo Scratchpad `kitty` (phải) / Text Editor (trái) |
| `SUPER + Q` | Đóng cửa sổ |
| `SUPER + F` | Toàn màn hình |
| `SUPER + Space` | Bật/tắt floating |
| `SUPER + SHIFT + L` | Đổi layout `dwindle` ↔ `scrolling` (`SUPER + [` / `]` chỉnh cột) |
| `SUPER + S` | Mở cài đặt giao diện Quickshell |
| `SUPER + N` / Rê chuột đồng hồ | Mở Dynamic Island ngang + Live Lyrics |
| `SUPER + SHIFT + W` | Ẩn / hiện thanh bar trên |
| `SUPER + O` | Mở Opacity Switcher (chỉnh độ trong suốt cửa sổ trực quan) |
| `SUPER + P` | Chuyển chế độ màn hình (laptop / màn rời / cả hai) |
| `SUPER + L` | Khóa màn hình |
| `ALT + Z` | Chuyển gõ tiếng Việt / tiếng Anh (`fcitx5` + Bamboo) |
| `SUPER + F1` | Bật/tắt Game Passthrough thuần |
| `SUPER + ALT + W` | Đổi hình nền ngẫu nhiên + tự đồng bộ màu theme |

## Gõ tiếng Việt (Fcitx5 + Bamboo / Unikey)

`install.sh` cài sẵn `fcitx5` + `fcitx5-bamboo` + `fcitx5-unikey` (đã cấu hình sẵn profile Bamboo, bật `PersistentVirtualKeyboard=True` cho Wayland, tắt XIM để ko gây delay game, và kèm wrapper `brave-browser-stable` đọc `~/.config/brave-flags.conf` với `--enable-wayland-ime`). Nhấn `ALT + Z` để bật/tắt gõ tiếng Việt.

## Gỡ cài đặt

```bash
./uninstall.sh
```
