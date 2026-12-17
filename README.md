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

## Phím tắt chính

| Phím tắt | Chức năng |
| --- | --- |
| `SUPER + T` | Mở terminal (`kitty`) |
| `SUPER + Z` | Bật/ẩn ngăn kéo Scratchpad `kitty` floating góc phải (`553×711`) |
| `SUPER + A` | Mở Quickshell Launcher (`APPS` / `CLIP` / `THEME`) |
| `SUPER + V` | Mở Clipboard History (`cliphist` + ảnh preview) |
| `SUPER + G` / Vuốt 3 ngón lên | Mở Workspace Overview toàn màn hình (vuốt 3 ngón xuống để đóng) |
| Vuốt 3 ngón trái / phải | Chuyển workspace kế tiếp / trước đó (1 workspace mỗi lần vuốt) |
| `SUPER + SHIFT + S` / `Print` | Mở LucidShot (Chụp / Vẽ / Ghim nổi / Quay màn hình + GIF) |
| `SUPER + B` | Mở trình duyệt |
| `SUPER + D` | Mở quản lý file (`nautilus`) |
| `SUPER + E` | Bật/ẩn ngăn kéo Scratchpad Text Editor floating góc trái (đối xứng `kitty`, mở song song được) |
| `SUPER + Q` | Đóng cửa sổ |
| `SUPER + F` | Toàn màn hình |
| `SUPER + Space` | Bật/tắt floating |
| `SUPER + S` | Mở cài đặt giao diện Quickshell |
| `SUPER + N` | Mở Side Panel & Thông báo |
| `SUPER + P` | Chuyển chế độ màn hình (laptop / màn rời / cả hai) |
| `SUPER + L` | Khóa màn hình |
| `SUPER + SHIFT + X` | Chuyển bộ gõ (`fcitx5` / XKB layout) |
| `SUPER + ALT + W` | Đổi hình nền ngẫu nhiên |

## Gõ tiếng Việt (Fcitx5 + Unikey)

`install.sh` cài sẵn `fcitx5` + `fcitx5-unikey`. Sau khi vào Hyprland, chạy `fcitx5-configtool` để thêm bộ gõ **Unikey** nếu chưa bật sẵn.

## Gỡ cài đặt

```bash
./uninstall.sh
```
