# Hyprland lilzieus

**Hyprland 0.57.2 + Quickshell** cho **Ubuntu 26.04 x86_64** — cài xong dùng ngay, tách riêng session GTK/dconf khỏi GNOME.

🌐 **Showcase:** https://lilzieusrye.github.io/hyprland-lilzieus/

## Demo

![Desktop](docs/assets/screenshots/01-desktop.webp)

| Terminal (`btop` · `cmatrix` · `cava` · `fastfetch`) | Dynamic Island & Live Lyrics |
| --- | --- |
| ![Terminal](docs/assets/screenshots/02-terminal.webp) | ![Dynamic Island](docs/assets/screenshots/05-sidepanel.webp) |

| Launcher (`APPS`) | Theme Picker (`27 presets + Matugen`) |
| --- | --- |
| ![Launcher](docs/assets/screenshots/03-launcher.webp) | ![Theme Picker](docs/assets/screenshots/04-theme-picker.webp) |

| Settings | Keybinds |
| --- | --- |
| ![Settings](docs/assets/screenshots/06-settings.webp) | ![Keybinds](docs/assets/screenshots/07-settings-keybinds.webp) |

| Wallpaper & Live MP4 Picker | Opacity Switcher |
| --- | --- |
| ![Wallpapers](docs/assets/screenshots/08-wallpapers.webp) | ![Opacity](docs/assets/screenshots/09-opacity.webp) |

| Workspace Overview | Lock Screen |
| --- | --- |
| ![Overview](docs/assets/screenshots/10-overview.webp) | ![Lock Screen](docs/assets/screenshots/11-lockscreen.webp) |

| Scratchpads (`kitty` · Text Editor) | Bottom Notch Dock & AudioWave |
| --- | --- |
| ![Scratchpads](docs/assets/screenshots/12-scratchpads.webp) | ![Dock](docs/assets/screenshots/13-dock.webp) |

## Cài đặt

```bash
git clone --depth 1 https://github.com/lilzieusrye/hyprland-lilzieus.git
cd hyprland-lilzieus
./install.sh
```

Log out → bấm bánh răng góc dưới phải ở màn hình đăng nhập GDM → chọn **`Hyprland lilzieus (0.57.2)`**.

Tùy chọn phổ biến (xem đủ bằng `./install.sh --help`):

```bash
./install.sh --dry-run          # Xem trước thay đổi (không sửa máy)
./install.sh --keep-shell       # Giữ nguyên .zshrc, kitty, starship, btop, cava, fastfetch
./install.sh --no-vietnamese    # Bỏ qua fcitx5 tiếng Việt
./install.sh --skip-wallpapers  # Chỉ cài hình nền mặc định, bỏ qua gói ~250 MB
./install.sh --build            # Tự biên dịch binary từ mã nguồn
```

## Gỡ cài đặt

```bash
./uninstall.sh                  # Gỡ & tự khôi phục config/binary gốc trước khi cài
./uninstall.sh --dry-run        # Xem trước file sẽ gỡ/khôi phục
./uninstall.sh --keep-shared    # Giữ lại .zshrc, kitty, starship, fcitx5...
./uninstall.sh --purge          # Gỡ sạch kèm xóa thư mục backup
```

*(Backup tự động lưu tại `~/.local/share/lilzieus-backups/`, các gói APT giữ nguyên để không ảnh hưởng ứng dụng khác.)*

## Keybinds cơ bản

| Phím tắt | Chức năng |
| --- | --- |
| `SUPER + T` | Terminal (`kitty`) |
| `SUPER + A` | Launcher (`Apps` / `Clip` / `Theme`) |
| `SUPER + B` / `SUPER + D` | Trình duyệt / Quản lý file |
| `SUPER + Q` | Đóng cửa sổ |
| `SUPER + F` / `SUPER + Space` | Toàn màn hình / Floating |
| `SUPER + ←` `→` `↑` `↓` | Ghim nửa hoặc góc màn hình (`↑` về 85%, `↓` về chỗ cũ) |
| `SUPER + G` | Workspace Overview |
| `SUPER + N` | Dynamic Island (Lịch · Thời tiết · Lyrics) |
| `SUPER + S` | Cài đặt (xem & sửa toàn bộ phím tắt ở tab **Keybinds**) |
| `SUPER + W` / `SUPER + .` | Wallpaper Picker / Đổi Dark–Light |
| `SUPER + V` / `SUPER + SHIFT + S` | Clipboard History / Screenshot Suite |
| `SUPER + P` | Chuyển chế độ màn hình |
| `SUPER + L` / `SUPER + \`` | Khóa màn hình / Power Menu |
| `ALT + Z` | Bật / tắt gõ tiếng Việt (`fcitx5-bamboo`) |

## Bản quyền & Mã nguồn bên thứ ba

- Config, script và giao diện Quickshell phát hành theo giấy phép **MIT** — xem [LICENSE](LICENSE).
- Binary bên thứ ba trên GitHub Releases (`Hyprland`, `Quickshell`, `mpvpaper`, `awww`, `matugen`, `hypridle`, `hyprsunset`) và font chữ tuân theo giấy phép gốc của từng dự án — xem chi tiết và link mã nguồn tại [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
