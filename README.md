# Hyprland lilzieus

**Hyprland 0.57.2 + Quickshell** prebuilt cho **Ubuntu 26.04 x86_64**, tách riêng hoàn toàn khỏi GNOME.

🌐 **Showcase & Tour:** https://lilzieusrye.github.io/hyprland-lilzieus/

## Demo

![Desktop](assets/screenshots/01-desktop.png)

| Terminal (`btop` · `cmatrix` · `cava` · `fastfetch`) | Dynamic Island & Live Lyrics |
| --- | --- |
| ![Terminal](assets/screenshots/02-terminal.png) | ![Dynamic Island](assets/screenshots/05-sidepanel.png) |

| Launcher (`APPS`) | Theme Picker (`27 presets + Matugen`) |
| --- | --- |
| ![Launcher](assets/screenshots/03-launcher.png) | ![Theme Picker](assets/screenshots/04-theme-picker.png) |

| Settings (`Appearance`) | Settings (`Keybinds`) |
| --- | --- |
| ![Settings](assets/screenshots/06-settings.png) | ![Keybinds](assets/screenshots/07-settings-keybinds.png) |

| Wallpaper & Live MP4 Picker | Opacity Switcher |
| --- | --- |
| ![Wallpapers](assets/screenshots/08-wallpapers.png) | ![Opacity](assets/screenshots/09-opacity.png) |

| Workspace Overview | Lock Screen |
| --- | --- |
| ![Overview](assets/screenshots/10-overview.png) | ![Lock Screen](assets/screenshots/11-lockscreen.png) |

| Scratchpads (`kitty` · Text Editor) | Bottom Notch Dock & AudioWave |
| --- | --- |
| ![Scratchpads](assets/screenshots/12-scratchpads.png) | ![Dock](assets/screenshots/13-dock.png) |

## Cài đặt

```bash
git clone --depth 1 https://github.com/lilzieusrye/hyprland-lilzieus.git
cd hyprland-lilzieus
./install.sh
```

Log out → ở màn hình đăng nhập GDM bấm bánh răng góc dưới phải → chọn **`Hyprland lilzieus (0.57.2)`**.

Gỡ cài đặt:

```bash
./uninstall.sh
```

## Keybinds

| Phím tắt | Chức năng |
| --- | --- |
| `SUPER + T` | Terminal (`kitty` + `zsh` + `starship`) |
| `SUPER + R` / `SUPER + E` | Scratchpad `kitty` (phải) / Text Editor (trái) |
| `SUPER + A` | Launcher (`APPS` / `CLIP` / `THEME`) |
| `SUPER + V` | Clipboard History (preview ảnh) |
| `SUPER + B` | Trình duyệt |
| `SUPER + D` | Quản lý file (`nautilus`) |
| `SUPER + Q` | Đóng cửa sổ |
| `SUPER + F` / `SUPER + Space` | Toàn màn hình / Floating |
| `SUPER + SHIFT + L` | Đổi layout `dwindle` ↔ `scrolling` (`SUPER + [` / `]` chỉnh cột) |
| `SUPER + G` | Workspace Overview (hoặc vuốt 3 ngón lên) |
| `SUPER + N` | Dynamic Island (Lịch · Thời tiết · Thông báo · Live Lyrics) |
| `SUPER + S` | Cài đặt Quickshell |
| `SUPER + W` / `SUPER + ALT + W` | Mở Wallpaper Picker / Đổi hình nền ngẫu nhiên + đồng bộ màu |
| `SUPER + .` | Chuyển nhanh Dark / Light mode |
| `SUPER + O` | Opacity Switcher (chỉnh độ trong suốt cửa sổ) |
| `SUPER + SHIFT + S` / `ALT + \`` | Screenshot Suite (Chụp · Vẽ · Ghim · Quay + GIF) / Chụp toàn màn |
| `SUPER + SHIFT + C` / `SUPER + C` | Color Picker / Todo & Nhắc việc |
| `SUPER + SHIFT + W` | Ẩn / hiện thanh bar trên |
| `SUPER + P` | Chuyển chế độ màn hình |
| `SUPER + L` / `SUPER + \`` | Khóa màn hình / Power Menu |
| `ALT + Z` | Bật / tắt gõ tiếng Việt (`fcitx5-bamboo`) |
| `SUPER + F1` | Bật / tắt Game Passthrough thuần |
