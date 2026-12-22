# Hyprland lilzieus

**Hyprland 0.57.2 + Quickshell** cho **Ubuntu 26.04 x86_64** — cài xong dùng ngay, tách riêng session GTK/dconf khỏi GNOME và tự động sao lưu / khôi phục config cũ khi gỡ.

🌐 **Showcase & Tour:** https://lilzieusrye.github.io/hyprland-lilzieus/

## Demo

![Desktop](assets/screenshots/01-desktop.png)

| Terminal (`btop` · `cmatrix` · `cava` · `fastfetch`) | Dynamic Island & Live Lyrics |
| --- | --- |
| ![Terminal](assets/screenshots/02-terminal.png) | ![Dynamic Island](assets/screenshots/05-sidepanel.png) |

| Launcher (`APPS`) | Theme Picker (`27 presets + Matugen`) |
| --- | --- |
| ![Launcher](assets/screenshots/03-launcher.png) | ![Theme Picker](assets/screenshots/04-theme-picker.png) |

| Settings (`HYPR//DECK`) | Settings (`Keybinds`) |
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

### Tùy chọn cài đặt

| Lệnh | Mô tả |
| --- | --- |
| `./install.sh` | Tải gói binary từ GitHub Releases (có xác thực `SHA256SUMS.txt`), cài toàn bộ binary vào `~/.local/` (chỉ cần `sudo` cho `apt` và GDM `.desktop`), backup config cũ, tự rollback nếu lỗi giữa chừng, và hỏi tải bộ 74 hình nền (~250 MB) từ [`hyprland-lilzieus-wallpapers`](https://github.com/lilzieusrye/hyprland-lilzieus-wallpapers). |
| `./install.sh --dry-run` | Xem trước toàn bộ gói, đường dẫn backup và file sẽ cài (không sửa máy, không gọi `sudo`). |
| `./install.sh --yes` | Chạy tự động không hỏi xác nhận (mặc định bỏ qua gói 250 MB hình nền trừ khi kèm `--with-wallpapers`). |
| `./install.sh --keep-shell` | Giữ nguyên cấu hình shell/CLI hiện có (`.zshrc`, `kitty`, `starship`, `btop`, `cava`, `fastfetch`, `brave-flags`). |
| `./install.sh --no-vietnamese` | Bỏ qua bộ gõ tiếng Việt (`fcitx5`, `fcitx5-bamboo`, `fcitx5-unikey` và `~/.config/fcitx5`). |
| `./install.sh --build` | Tự biên dịch toàn bộ binary từ mã nguồn upstream (pin 100% commit SHA trong [`scripts/versions.env`](scripts/versions.env) + `cargo --locked`). |
| `./install.sh --skip-wallpapers` | Chỉ cài hình nền mặc định (`23.png`), bỏ qua bộ hình nền mở rộng. |
| `./install.sh --with-wallpapers` | Tự động tải trọn bộ 74 hình nền (55 ảnh + 19 live MP4) không cần hỏi. |

### Kiểm tra sức khỏe & Build tái lập (Reproducible Build)

- **Kiểm tra sau cài đặt / runtime:** `bash scripts/doctor.sh` kiểm tra binary, `ldd` shared libraries, tính hợp lệ JSON, quyền file, nhóm `video`/`i2c`, `hyprctl configerrors` và bảo mật Lock IPC.
- **Tự build sạch trong container Ubuntu 26.04:**
  ```bash
  docker build --output type=local,dest=./dist -f Dockerfile.build .
  ```
- **Xác thực SLSA Provenance cho binary trên GitHub Releases:** các bản release dựng tự động qua [`.github/workflows/build-release.yml`](.github/workflows/build-release.yml) đều đính kèm `BUILD_MANIFEST.json`, `SHA256SUMS.txt` và chứng thực `actions/attest-build-provenance` (kiểm chứng bằng `gh attestation verify`).
- **Chạy bộ test & lint toàn repo:** `bash scripts/check-repo.sh` (chạy `bash -n`, `shellcheck`, `py_compile`, JSON check, đồng bộ phím tắt 3 chiều, kiểm tra bảo mật và 42 bài test `install -> edit -> upgrade -> rollback -> uninstall` trong fake `$HOME`).

### Gỡ cài đặt

```bash
./uninstall.sh             # Gỡ & tự khôi phục toàn bộ config gốc đã backup
./uninstall.sh --dry-run   # Xem trước file sẽ gỡ/khôi phục và danh sách file bạn đã tự chỉnh (SHA-256)
./uninstall.sh --keep-shared # Chỉ gỡ phần Hyprland/Quickshell, giữ lại .zshrc, kitty, starship, fcitx5...
./uninstall.sh --purge     # Gỡ sạch kèm xóa luôn thư mục ~/.local/share/lilzieus-backups/
```

`uninstall.sh` đọc manifest JSON thuần (`~/.local/state/lilzieus/install-manifest.json`, không `source` shell), kiểm tra xác nhận máy đã cài gói này mới chạy, đối chiếu SHA-256 để báo trước các file bạn đã tự chỉnh sau khi cài, lưu dự phòng vào `~/.local/share/lilzieus-backups/pre-uninstall-*`, tự động khôi phục toàn bộ config gốc (`.zshrc`, `kitty`, `btop`, `fcitx5`, `xdg-desktop-portal`, `systemd/user`, `~/.icons/default/index.theme`, ...), và gỡ con trỏ `Lilzieus-Obsidian` sạch sẽ nếu trước đó chưa có theme con trỏ mặc định.

## Tách biệt với GNOME & những gì dùng chung

- **Tách riêng khỏi GNOME:** GTK 3/4 (`settings.ini`, `gtk.css`) và `dconf` của Hyprland nằm trong `~/.local/share/lilzieus-session/`, nên đổi theme / dark-light trong Hyprland không làm thay đổi giao diện hay `dconf` bên GNOME.
- **Dùng chung ở `$HOME` (được backup tự động khi cài và khôi phục khi gỡ):**
  - Terminal & CLI: `~/.config/kitty`, `~/.config/btop`, `~/.config/cava`, `~/.config/fastfetch`, `~/.config/starship.toml`, `~/.zshrc`
  - Bộ gõ & Portal: `~/.config/fcitx5`, `~/.config/xdg-desktop-portal/hyprland-portals.conf`
  - Con trỏ mặc định: `~/.icons/default/index.theme` và `~/.local/share/icons/default/index.theme`

## Quyền riêng tư & Kết nối mạng

Shell chạy gần như hoàn toàn cục bộ, ngoại trừ 2 tính năng có gọi mạng:

1. **Thời tiết (`WeatherState.qml` — dùng chung cho `Bar.qml`, `CalendarWeather.qml`, `Lock.qml`):**
   - Nếu để trống tên thành phố (`weatherCity`), shell gọi `http://ip-api.com` để tự nhận tọa độ từ IP rồi lấy thời tiết từ `api.open-meteo.com`.
   - **Cách tắt tra IP:** mở **Settings (`SUPER + S`) → `SYSTEM` → `ONLINE & PRIVACY` → `Weather City`**, nhập tên thành phố thủ công (ví dụ `Hanoi`) rồi bấm **APPLY**. Khi đã đặt thành phố, shell chỉ gọi `geocoding-api.open-meteo.com` và `api.open-meteo.com` qua HTTPS và không gọi `ip-api.com` nữa.
2. **Live Lyrics (`config/quickshell/scripts/lyrics.py`):**
   - Khi mở Dynamic Island (`SUPER + N`) lúc đang phát nhạc, script gửi tên bài hát + ca sĩ tới `lrclib.net` (và nếu video dài hơn bản audio > 3.5 giây sẽ tìm video ID trên `youtube.com` rồi hỏi `sponsor.ajay.app` để tự bù đoạn intro MV). Kết quả được cache cục bộ tại `~/.cache/lilzieus/lyrics/`.
   - **Cách tắt:** bấm nút biểu tượng lyrics ở góc phải khung lời bài hát trong Dynamic Island, hoặc tắt **`Online Lyrics Lookup`** trong **Settings (`SUPER + S`) → `SYSTEM` → `ONLINE & PRIVACY`**.
3. **Bảo mật cục bộ:**
   - **Lock Screen (`Lock.qml`):** chỉ mở khóa bằng xác thực PAM (không có IPC `unlock` / `toggle`).
   - **Bluetooth Agent (`bt-agent.py`):** mọi yêu cầu ghép đôi, xác nhận passkey hoặc cấp quyền dịch vụ đều hiện popup **Đồng ý / Từ chối** và không tự động đánh dấu thiết bị là `Trusted`.

## Keybinds

*(Đồng bộ 1:1 giữa `config/hypr/keybinds.lua`, `config/quickshell/state/binds.lua` và `Settings → Keybinds`.)*

| Phím tắt | Chức năng |
| --- | --- |
| `SUPER + T` | Terminal (`kitty` + `zsh` + `starship`) |
| `SUPER + R` / `SUPER + E` | Scratchpad `kitty` (phải) / Text Editor (trái) |
| `SUPER + A` | Launcher (`APPS` / `CLIP` / `THEME`) |
| `SUPER + V` | Clipboard History (preview ảnh) |
| `SUPER + B` | Trình duyệt mặc định |
| `SUPER + D` | Quản lý file (`nautilus`) |
| `SUPER + Q` | Đóng cửa sổ |
| `SUPER + F` / `SUPER + Space` | Toàn màn hình / Floating |
| `SUPER + G` | Workspace Overview (hoặc vuốt 3 ngón lên) |
| `SUPER + N` | Dynamic Island (Lịch · Thời tiết · Thông báo · Live Lyrics) |
| `SUPER + S` | Cài đặt `HYPR//DECK` (Appearance · Themes · **Wallpaper** · Dock · Display · Audio · Input · Net · BT · Keybinds · System/Privacy) |
| `SUPER + W` / `SUPER + ALT + W` | Mở Wallpaper Picker / Đổi hình nền ngẫu nhiên |
| `SUPER + .` | Chuyển nhanh Dark / Light mode |
| `SUPER + O` | Opacity Switcher (chỉnh độ trong suốt cửa sổ) |
| `SUPER + C` / `SUPER + SHIFT + C` | Notes & Reminders / Color Picker |
| `SUPER + SHIFT + W` | Ẩn / hiện Top Bar |
| `SUPER + SHIFT + S` / `ALT + \`` | Screenshot Suite (Chụp · Vẽ · Ghim · Quay + GIF) / Chụp toàn màn |
| `SUPER + SHIFT + L` | Đổi layout cửa sổ `dwindle` / `scrolling` (`SUPER + [ / ]` chỉnh độ rộng cột) |
| `SUPER + SHIFT + X` | Chuyển layout bàn phím (hoặc backup chuyển bộ gõ) |
| `SUPER + M` | Tắt / bật micro |
| `SUPER + P` | Chuyển chế độ màn hình (laptop / màn rời) |
| `SUPER + L` / `SUPER + \`` | Khóa màn hình / Power Menu |
| `SUPER + F1` | Bật / tắt Game Passthrough thuần |
| `ALT + Z` | Bật / tắt gõ tiếng Việt (`fcitx5-bamboo`) |

## Bản quyền & Mã nguồn bên thứ ba

- Config, script và giao diện Quickshell trong repo này phát hành theo giấy phép **MIT** — xem [LICENSE](LICENSE).
- Các binary bên thứ ba phát hành qua GitHub Releases (`Hyprland`, `Quickshell`, `mpvpaper`, `awww`, `matugen`, `hypridle`, `hyprsunset`) và font chữ tuân theo giấy phép gốc của từng dự án (`BSD-3-Clause`, `LGPL-3.0`, `GPL-2.0`, `GPL-3.0`, `OFL-1.1`) — xem đầy đủ bảng giấy phép và link mã nguồn tại [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
