# Third-Party Licenses & Source Code Links

The dotfiles, Quickshell QML modules, Lua configs, and helper scripts authored in this repository are licensed under the **MIT License** (see [LICENSE](LICENSE)).

Prebuilt binaries published via **GitHub Releases** (`hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz`) and bundled fonts are third-party open-source projects distributed unmodified under their respective upstream licenses below.

## Prebuilt Binaries (GitHub Releases)

| Component | Version / Revision | License | Upstream Source |
| --- | --- | --- | --- |
| **Hyprland** | `v0.57.2` (`11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947`) | BSD-3-Clause | https://github.com/hyprwm/Hyprland |
| **aquamarine** | `0.16.0` | BSD-3-Clause | https://github.com/hyprwm/aquamarine |
| **hyprcursor** | `0.1.13` | BSD-3-Clause | https://github.com/hyprwm/hyprcursor |
| **hyprgraphics** | `0.6.0` | BSD-3-Clause | https://github.com/hyprwm/hyprgraphics |
| **hyprlang** | `0.6.8` | BSD-3-Clause | https://github.com/hyprwm/hyprlang |
| **hyprtoolkit** | `0.7.0` | BSD-3-Clause | https://github.com/hyprwm/hyprtoolkit |
| **hyprutils** | `0.14.3` | BSD-3-Clause | https://github.com/hyprwm/hyprutils |
| **hyprwire** | `0.3.1` | BSD-3-Clause | https://github.com/hyprwm/hyprwire |
| **hyprwayland-scanner** | paired with Hyprland `v0.57.2` | BSD-3-Clause | https://github.com/hyprwm/hyprwayland-scanner |
| **hypridle** | `v0.1.7` | BSD-3-Clause | https://github.com/hyprwm/hypridle |
| **hyprsunset** | `v0.4.0` | BSD-3-Clause | https://github.com/hyprwm/hyprsunset |
| **Quickshell** | `0.3.2` (`9b0f339b19057f4731bf3b48293307d7ef241671`) | **LGPL-3.0-only** | https://git.outfoxxed.me/quickshell/quickshell (mirror: https://github.com/quickshell-mirror/quickshell) |
| **mpvpaper** & `mpvpaper-holder` | upstream `master` | **GPL-3.0-or-later** | https://github.com/GhostNaN/mpvpaper |
| **awww** & `awww-daemon` | `v0.12.1` | **GPL-3.0-only** | https://codeberg.org/LGFae/awww |
| **matugen** | `v4.2.0` | **GPL-2.0-or-later** | https://github.com/InioX/matugen |

### GPL / LGPL Corresponding Source & Reproducibility Notice

For all **GPL-2.0**, **GPL-3.0**, and **LGPL-3.0** components distributed in binary form via GitHub Releases (`mpvpaper`, `awww`, `matugen`, `Quickshell`):

1. All binaries are built unmodified from the upstream repositories listed above.
2. You can reproduce every binary locally from upstream source code using [`scripts/build-binaries.sh`](scripts/build-binaries.sh) or `./install.sh --build`.
3. Full license texts are available from the Free Software Foundation:
   - GPL-2.0: https://www.gnu.org/licenses/old-licenses/gpl-2.0.txt
   - GPL-3.0: https://www.gnu.org/licenses/gpl-3.0.txt
   - LGPL-3.0: https://www.gnu.org/licenses/lgpl-3.0.txt

## Bundled Fonts (`fonts/lilzieus/`)

| Font | License | Upstream Source |
| --- | --- | --- |
| **Google Sans Flex** | SIL OFL 1.1 (`fonts/lilzieus/OFL-GoogleSansFlex.txt`) | https://github.com/googlefonts/googlesans-flex |
| **Barlow** (license notice included) | SIL OFL 1.1 (`fonts/lilzieus/OFL-Barlow.txt`) | https://github.com/jpt/barlow |
| **JetBrains Mono & JetBrainsMono Nerd Font** | SIL OFL 1.1 | https://github.com/JetBrains/JetBrainsMono · https://github.com/ryanoasis/nerd-fonts |
| **Iosevka Nerd Font** | SIL OFL 1.1 | https://github.com/be5invis/Iosevka · https://github.com/ryanoasis/nerd-fonts |
| **Roboto Mono** | Apache-2.0 | https://github.com/googlefonts/RobotoMono |
| **Symbols Nerd Font** | MIT | https://github.com/ryanoasis/nerd-fonts |
| **Tabler Icons** (`TablerIconsBar.ttf`) | MIT | https://github.com/tabler/tabler-icons |

## Wrappers

- `bin/cmatrix` is a shell wrapper around Ubuntu's system `/usr/bin/cmatrix` (GPL-3.0-or-later); this repository does not redistribute the `cmatrix` binary.
- `bin/brave-browser-stable` is a shell wrapper around `/usr/bin/brave-browser-stable` if installed by the user.
