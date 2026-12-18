# Hyprland lilzieus (0.57.2 + Quickshell) — Ubuntu 26.04

Gói cài đặt giao diện **Hyprland 0.57.2 + Quickshell** (kèm sẵn binary đã build cho **Ubuntu 26.04 x86_64**), hỗ trợ máy **Intel và AMD**, tách riêng hoàn toàn khỏi GNOME mặc định của Ubuntu.

## Ảnh chụp hệ thống

![Desktop](assets/screenshots/desktop.png)

| Launcher | Settings | Side Panel |
| --- | --- | --- |
| ![Launcher](assets/screenshots/launcher.png) | ![Settings](assets/screenshots/settings.png) | ![Side Panel](assets/screenshots/sidepanel.png) |

## Cách cài đặt

### Clone trực tiếp từ GitHub

```bash
git clone --depth 1 https://github.com/lilzieusrye/hyprland-lilzieus.git
cd hyprland-lilzieus
./install.sh
```


Sau khi cài xong:
1. **Log out** khỏi phiên Ubuntu hiện tại.
2. Ở màn hình đăng nhập GDM, bấm biểu tượng **bánh răng** góc dưới bên phải → chọn **`Hyprland lilzieus (0.57.2)`** → đăng nhập.

## Tính năng nổi bật

- **Dynamic Island ngang:** rê chuột vào cụm đồng hồ trên bar để thả xuống (rời chuột tự thu), gồm Lịch / Thời tiết, Quick Actions, Thông báo và **Live Synced Lyrics** chạy chữ mượt theo nhạc đang phát (tự tìm lời từ `lrclib.net`, bấm vào câu để tua).
- **Hover Wi-Fi & Bluetooth trên Bar:** rê chuột vào icon Wi-Fi / Bluetooth để xem danh sách mạng & thiết bị, bật/tắt nguồn, nhập pass Wi-Fi và kết nối/ngắt 1 chạm.
- **Audio Wave (Top / Bottom):** sóng nhạc stereo `cava` (0% CPU khi im lặng), chọn neo mép trên hoặc mép dưới trong **Settings → Dock & Wave**; ở mép trên tự làm mờ riêng sau lưng các island của bar và sáng full khi ẩn bar.
- **Game Passthrough (`SUPER + F1`):** công tắc thuần nhả 100% phím tắt desktop + tạm tắt `fcitx5` & `cava` để input phím chuột đi thẳng vào game ko delay.
- **Tự đổi hình nền + đồng bộ màu theme** mỗi 5 phút (`wallpaper-random.timer`).

## Phím tắt chính

| Phím tắt | Chức năng |
| --- | --- |
| `SUPER + T` | Mở terminal (`kitty`) |
| `SUPER + R` | Bật/ẩn ngăn kéo Scratchpad `kitty` floating góc phải (`553×711`) |
| `SUPER + E` | Bật/ẩn ngăn kéo Scratchpad Text Editor floating góc trái (đối xứng `kitty`, mở song song được) |
| `SUPER + A` | Mở Quickshell Launcher (`APPS` / `CLIP` / `THEME`) |
| `SUPER + V` | Mở Clipboard History (`cliphist` + ảnh preview) |
| `SUPER + G` / Vuốt 3 ngón lên | Mở Workspace Overview toàn màn hình (vuốt 3 ngón xuống để đóng) |
| Vuốt 3 ngón trái / phải | Chuyển workspace kế tiếp / trước đó (1 workspace mỗi lần vuốt) |
| `SUPER + SHIFT + S` / `Print` | Mở LucidShot (Chụp / Vẽ / Ghim nổi / Quay màn hình + GIF) |
| `SUPER + B` | Mở trình duyệt |
| `SUPER + D` | Mở quản lý file (`nautilus`) |
| `SUPER + Q` | Đóng cửa sổ |
| `SUPER + F` | Toàn màn hình |
| `SUPER + Space` | Bật/tắt floating |
| `SUPER + S` | Mở cài đặt giao diện Quickshell |
| `SUPER + N` / Rê chuột cụm đồng hồ | Mở Dynamic Island ngang (Lịch / Thời tiết / Quick Actions / Thông báo / Live Lyrics) |
| `SUPER + SHIFT + W` | Ẩn / hiện thanh bar trên |
| `SUPER + O` | Mở Opacity Switcher (chỉnh độ trong suốt cửa sổ trực quan) |
| `SUPER + P` | Chuyển chế độ màn hình (laptop / màn rời / cả hai) |
| `SUPER + L` | Khóa màn hình |
| `CTRL + Space` / `SUPER + SHIFT + X` | Chuyển gõ tiếng Việt / tiếng Anh (`fcitx5`, đã tắt XIM cho game XWayland/Proton) |
| `SUPER + F1` | Bật/tắt Game Passthrough thuần (nhả sạch phím tắt + tắt tạm `fcitx5` & `cava`) |
| `SUPER + ALT + W` | Đổi hình nền ngẫu nhiên + tự đồng bộ màu theme |

## Gõ tiếng Việt (Fcitx5 + Unikey)

`install.sh` cài sẵn `fcitx5` + `fcitx5-unikey`. Sau khi vào Hyprland, chạy `fcitx5-configtool` để thêm bộ gõ **Unikey** nếu chưa bật sẵn.

## Gỡ cài đặt

```bash
./uninstall.sh
```
