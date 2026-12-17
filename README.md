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
- **Tách riêng khỏi GNOME:** dùng `XDG_CONFIG_HOME` & `DCONF_PROFILE` riêng tại `~/.local/share/lilzieus-session`, tự đồng bộ biến môi trường vào `dbus`/`systemd --user`, backup config cũ vào `~/.config-backup-lilzieus-*`.
- **Tối ưu mượt & nhẹ trên Intel/AMD:** tự bật tần số quét tối đa (`highrr`), bật `new_render_scheduling` + `direct_scanout = 2` (chỉ game) + `vfr`, tinh chỉnh blur nhẹ GPU, chạy `kitty` native Wayland, bật Intel VA-API cho Brave (`brave-flags.conf`), `AudioWave` vẽ bằng GPU SceneGraph 30fps (64 band, qua `pulse`/PipeWire-Pulse) và tự tạm dừng khi fullscreen, tinh chỉnh `repeat_rate`/`repeat_delay` nhạy hơn.
- **Kèm sẵn bộ 47 hình nền chất lượng cao:** tự copy vào `~/Pictures/Wallpapers` khi chạy `./install.sh`, tự bỏ qua đổi hình nền khi đang fullscreen.
- **Tự nhận phần cứng & app:** tự nhận cổng màn hình `eDP-*` / `HDMI-*` / `DP-*` (kèm overlay `DisplaySwitcher` qua `SUPER + P`), hệ thống âm thanh phản hồi (`sounds/`), và trình duyệt sẵn có (`brave` / `chrome` / `firefox`).
- **Tích hợp sẵn bộ công cụ Quickshell đồng bộ theme:**
  - **Workspace Overview (`SUPER + G`):** lưới toàn màn hình tự tối ưu diện tích hiện live preview (`ScreencopyView`) toàn bộ workspace, click nhảy nhanh, kéo thả chuyển/swap cửa sổ, chuột giữa hoặc nút `×` đóng nhanh.
  - **Quickshell Launcher (`SUPER + A` / `SUPER + V`):** giao diện phẳng cỡ lớn gồm 3 chế độ `APPS` (fuzzy search + MRU + nhảy tới cửa sổ đang mở), `CLIP` (`cliphist` kèm ảnh thumbnail & preview lớn), `THEME` (27 preset + Dark/Light + Matugen).
  - **LucidShot (`SUPER + SHIFT + S` / `Print`):** đóng băng màn hình hỗ trợ `SHOT` (chọn vùng / tự snap cửa sổ / toàn màn hình, vẽ chú thích `PEN`/`ARROW`/`BOX`/`MARK`/`BLUR`, **ghim ảnh nổi trên mọi cửa sổ** qua `PinBoard`) và `RECORD` (`wf-recorder` thu tiếng hệ thống + xuất GIF qua `ffmpeg`).
  - **Notch Dock & Audio Wave:** thanh dock đáy kiểu notch bo cong mềm (`DockFlare`), nút Launcher 2×2, tự nhận app đã cài để ghim mặc định, gom app đang mở kèm chấm trạng thái & badge đếm cửa sổ, menu chuột phải (ghim/bỏ ghim, đóng cửa sổ, bật/tắt **Auto-Hide** & **Audio Wave**); dải sóng nhạc stereo chạy xuyên suốt mép đáy màn hình (`cava` tự kích hoạt qua PipeWire, `0%` CPU khi im lặng, tự tách gọn quanh dock).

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
