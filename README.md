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
| `./install.sh` | Tải gói binary từ GitHub Releases (xác thực SHA-256 đối chiếu với `SHA256SUMS.txt` đã pin trong repo), cài binary vào `~/.local/` (chỉ dùng `sudo` cho `apt` và GDM `.desktop`), backup mọi file/binary/config cũ trước khi thay, tự rollback nếu lỗi hoặc nhấn `Ctrl+C`, và hỏi tải bộ 74 hình nền (~250 MB) từ [`hyprland-lilzieus-wallpapers`](https://github.com/lilzieusrye/hyprland-lilzieus-wallpapers). |
| `./install.sh --dry-run` | Xem trước toàn bộ gói, đường dẫn backup và file sẽ cài (không sửa máy, không gọi `sudo`). |
| `./install.sh --yes` | Chạy tự động không hỏi xác nhận (mặc định bỏ qua gói 250 MB hình nền trừ khi kèm `--with-wallpapers`). |
| `./install.sh --keep-shell` | Giữ nguyên cấu hình shell/CLI hiện có (`.zshrc`, `kitty`, `starship`, `btop`, `cava`, `fastfetch`, `brave-flags`). |
| `./install.sh --no-vietnamese` | Bỏ qua bộ gõ tiếng Việt (`fcitx5`, `fcitx5-bamboo`, `fcitx5-unikey` và `~/.config/fcitx5`). |
| `./install.sh --build` | Tự biên dịch toàn bộ binary từ mã nguồn upstream (pin 100% commit SHA trong [`scripts/versions.env`](scripts/versions.env) + `cargo --locked`), xác thực `SHA256SUMS.txt` và lưu `BUILD_MANIFEST.json`. |
| `./install.sh --verify-attestation` | Bật thêm xác thực mật mã SLSA Build Provenance qua `gh attestation verify` khi tải binary từ GitHub Releases. |
| `./install.sh --skip-wallpapers` | Chỉ cài hình nền mặc định (`23.png`), bỏ qua bộ hình nền mở rộng. |
| `./install.sh --with-wallpapers` | Tự động tải trọn bộ 74 hình nền (55 ảnh + 19 live MP4) không cần hỏi. |

### Kiểm tra sức khỏe, Xác thực & Build tái lập (Reproducible Build)

- **Checksum vs Chữ ký SLSA:** `SHA256SUMS.txt` kiểm tra tính toàn vẹn của gói binary (không bỏ qua kiểm tra ở bất kỳ luồng tải hay local archive/tree nào trừ khi chủ động truyền `--allow-unverified-local`). Để xác thực nguồn build mật mã từ GitHub Actions, dùng `./install.sh --verify-attestation` (gọi `gh attestation verify` đối chiếu SLSA provenance do [`.github/workflows/build-release.yml`](.github/workflows/build-release.yml) ký).
- **Kiểm tra sau cài đặt / runtime:** `bash scripts/doctor.sh` kiểm tra binary, `ldd` shared libraries, tính hợp lệ JSON, trạng thái transaction/manifest, quyền file, nhóm `video`/`i2c`, `hyprctl configerrors` và bảo mật Lock IPC.
- **Tự build sạch trong container Ubuntu 26.04:**
  ```bash
  docker build --output type=local,dest=./dist -f Dockerfile.build .
  ```
  Xuất ra `hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz`, `SHA256SUMS.txt` và `BUILD_MANIFEST.json` (ghi đủ commit SHA 16 repo, version compiler/CMake/Meson/Rust, các gói `-dev` trong `dpkg` và SHA-256 từng file).
- **Chạy bộ test & lint toàn repo:** `bash scripts/check-repo.sh` (chạy `bash -n`, `shellcheck`, Python `ast.parse`, JSON check, đồng bộ phím tắt 3 chiều, kiểm tra bảo mật và bộ integration test đầy đủ trong fake `$HOME`).

### Gỡ cài đặt, Chính sách Backup & Khôi phục

```bash
./uninstall.sh             # Gỡ & tự khôi phục về trạng thái gốc trước lần cài đầu tiên
./uninstall.sh --dry-run   # Xem trước mọi file sẽ gỡ/khôi phục và danh sách file bạn đã tự chỉnh (SHA-256)
./uninstall.sh --keep-shared # Chỉ gỡ phần Hyprland/Quickshell, giữ lại .zshrc, kitty, starship, fcitx5...
./uninstall.sh --keep-groups # Giữ nguyên nhóm hệ thống i2c/video kể cả khi installer đã thêm
./uninstall.sh --recover   # Rollback an toàn (idempotent) nếu lần cài trước bị ngắt đột ngột / mất điện
./uninstall.sh --purge     # Gỡ sạch kèm xóa luôn thư mục ~/.local/share/lilzieus-backups/
```

- **Manifest & Transaction:** `install.sh` ghi nhật ký transaction (`~/.local/state/lilzieus/install-transaction.json`, trạng thái `installing` → commit/xóa khi xong hoặc `failed`/`rolled_back` khi lỗi/`Ctrl+C`/`SIGTERM`) và quản lý toàn bộ tài nguyên (kể cả `~/.local/bin/*`, `~/.local/opt/hyprland-0.57.2`, `~/.local/share/lilzieus-session`, font, cursor, systemd user units, `state.json` và file GDM `.desktop`) trong manifest JSON v3 (`~/.local/state/lilzieus/install-manifest.json`, không bao giờ `source` shell).
- **Chính sách nâng cấp & khôi phục:** Khi chạy `./install.sh` để nâng cấp, backup gốc trước lần cài đầu (`pre-install-*`) và cấu hình theme/hình nền đang dùng (`state.json`) đều được **giữ nguyên**; mỗi lần nâng cấp tạo thêm bản lưu `upgrade-*` kèm `metadata.json` (mặc định giữ 5 bản gần nhất, không bao giờ tự xóa backup gốc). Khi chạy `./uninstall.sh`, hệ thống khôi phục về **trạng thái trước lần cài đầu tiên**, đồng thời sao lưu các file bạn đã tự chỉnh vào `~/.local/share/lilzieus-backups/pre-uninstall-*`.
- **Gói APT & nhóm hệ thống:** `install.sh` ghi nhận rõ gói nào mới cài và nhóm `i2c`/`video` nào do installer thêm vào `system_changes` trong manifest. Khi gỡ, `uninstall.sh` **cố tình giữ lại các gói APT** để không làm hỏng ứng dụng khác, và chỉ hoàn nguyên nhóm `i2c`/`video` nếu chính installer là bên đã thêm (có thể giữ nguyên bằng `--keep-groups`). Thư mục hình nền `~/Pictures/Wallpapers` cũng được giữ nguyên.

## Tách biệt với GNOME & những gì dùng chung

- **Tách riêng khỏi GNOME:** GTK 3/4 (`settings.ini`, `gtk.css`) và `dconf` của Hyprland nằm trong `~/.local/share/lilzieus-session/`, nên đổi theme / dark-light trong Hyprland không làm thay đổi giao diện hay `dconf` bên GNOME.
- **Dùng chung ở `$HOME` (được backup tự động khi cài và khôi phục khi gỡ):**
  - Terminal & CLI: `~/.config/kitty`, `~/.config/btop`, `~/.config/cava`, `~/.config/fastfetch`, `~/.config/starship.toml`, `~/.zshrc`
  - Bộ gõ & Portal: `~/.config/fcitx5`, `~/.config/xdg-desktop-portal/hyprland-portals.conf`
  - Con trỏ mặc định: `~/.icons/default/index.theme` và `~/.local/share/icons/default/index.theme`

## Quyền riêng tư & Kết nối mạng

Shell chạy gần như hoàn toàn cục bộ, ngoại trừ 2 tính năng có gọi mạng:

1. **Thời tiết (`WeatherState.qml` — dùng chung cho `Bar.qml`, `CalendarWeather.qml`, `Lock.qml`):**
   - Toàn bộ truy vấn đều đi qua **HTTPS**: nếu để trống tên thành phố (`weatherCity`), shell gọi `https://ipwho.is/` để nhận tọa độ từ IP rồi lấy dự báo từ `https://api.open-meteo.com`.
   - **Cách tắt tra IP hoặc tắt hẳn mạng thời tiết:** mở **Settings (`SUPER + S`) → `SYSTEM` → `ONLINE & PRIVACY`**:
     - Nhập tên thành phố thủ công vào **`Weather City`** (ví dụ `Hanoi`) rồi bấm **APPLY** → shell chỉ gọi `https://geocoding-api.open-meteo.com` và `https://api.open-meteo.com`, không gọi `ipwho.is` nữa.
     - Hoặc tắt hẳn **`Online Weather Lookup`** để chạy hoàn toàn ngoại tuyến (không gọi bất kỳ API thời tiết hay IP nào).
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
