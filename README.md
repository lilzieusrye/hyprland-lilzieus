# Hyprland lilzieus (0.57.2 + Quickshell) — Ubuntu 26.04

Gói cài đặt giao diện **Hyprland 0.57.2 + Quickshell** (kèm sẵn binary đã build cho **Ubuntu 26.04 x86_64**), hỗ trợ máy **Intel và AMD**, tách riêng hoàn toàn khỏi GNOME mặc định của Ubuntu.

## Cách cài đặt

### Cách 1: Clone trực tiếp từ GitHub (khuyên dùng)

```bash
git clone --depth 1 https://github.com/lilzieusrye/hyprland-lilzieus.git
cd hyprland-lilzieus
./install.sh
```

### Cách 2: Tải file nén từ GitHub Releases

```bash
curl -LO https://github.com/lilzieusrye/hyprland-lilzieus/releases/latest/download/hyprland-lilzieus-ubuntu2604.tar.gz
tar -xzf hyprland-lilzieus-ubuntu2604.tar.gz
cd hyprland-lilzieus-ubuntu2604
./install.sh
```

Sau khi cài xong:
1. **Log out** khỏi phiên Ubuntu hiện tại.
2. Ở màn hình đăng nhập GDM, bấm biểu tượng **bánh răng** góc dưới bên phải → chọn **`Hyprland lilzieus (0.57.2)`** → đăng nhập.

## Bao gồm những gì

- **Prebuilt binaries (Ubuntu 26.04 x86_64):** `Hyprland 0.57.2`, `quickshell` (`qs`), `awww`, `hypridle`, `matugen`, `mpvpaper` (tự động `patchelf` `RUNPATH` thành `$ORIGIN/../lib` khi cài).
- **Tách riêng khỏi GNOME:** dùng `XDG_CONFIG_HOME` & `DCONF_PROFILE` riêng tại `~/.local/share/lilzieus-session`, backup config cũ vào `~/.config-backup-lilzieus-*`.
- **Tối ưu mượt trên Intel/AMD:** tắt blur/shadow nặng, bật `vfr`, tắt spam debug log, tự bỏ qua đổi hình nền khi đang fullscreen, chuyển workspace + delay `0.5s` trước khi tắt màn rời.
- **Tự nhận phần cứng & app:** tự nhận cổng màn hình `eDP-*` / `HDMI-*` / `DP-*` và trình duyệt sẵn có (`brave` / `chrome` / `firefox`).

## Phím tắt chính

| Phím tắt | Chức năng |
| --- | --- |
| `SUPER + T` | Mở terminal (`kitty`) |
| `SUPER + A` | Mở app launcher (`rofi`) |
| `SUPER + B` | Mở trình duyệt |
| `SUPER + X` | Mở quản lý file (`nautilus`) |
| `SUPER + E` | Mở Text Editor |
| `SUPER + Q` | Đóng cửa sổ |
| `SUPER + F` | Toàn màn hình |
| `SUPER + Space` | Bật/tắt floating |
| `SUPER + S` | Mở cài đặt giao diện Quickshell |
| `SUPER + N` | Mở Side Panel |
| `SUPER + P` | Chuyển chế độ màn hình (laptop / màn rời / cả hai) |
| `SUPER + Tab` | Khóa màn hình |
| `SUPER + ALT + W` | Đổi hình nền ngẫu nhiên |

## Gõ tiếng Việt (Fcitx5 + Unikey)

`install.sh` cài sẵn `fcitx5` + `fcitx5-unikey`. Sau khi vào Hyprland, chạy `fcitx5-configtool` để thêm bộ gõ **Unikey** nếu chưa bật sẵn.

## Gỡ cài đặt

```bash
./uninstall.sh
```
