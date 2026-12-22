#!/usr/bin/env bash
# Reproducible source build script for hyprland-lilzieus binaries on Ubuntu 26.04 x86_64.
# Compiles Hyprland 0.57.2 (+ Hypr ecosystem libs), Quickshell 0.3.2, awww 0.12.1,
# matugen 4.2.0, hypridle v0.1.7, hyprsunset v0.4.0, and mpvpaper from pinned upstream
# sources, then packages hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz + SHA256SUMS.txt.
set -euo pipefail

OUT_DIR="$(pwd)/dist"
WORK_DIR=""
SKIP_APT=0
JOBS="${JOBS:-$(nproc)}"

# Pinned upstream versions / commits
HYPRLAND_TAG="v0.57.2"
HYPRUTILS_TAG="v0.14.3"
HYPRLANG_TAG="v0.6.8"
HYPRCURSOR_TAG="v0.1.13"
HYPRGRAPHICS_TAG="v0.6.0"
HYPRWIRE_TAG="v0.3.1"
AQUAMARINE_TAG="v0.16.0"
HYPRTOOLKIT_TAG="v0.7.0"
HYPRIDLE_TAG="v0.1.7"
HYPRSUNSET_TAG="v0.4.0"
QUICKSHELL_REV="9b0f339b19057f4731bf3b48293307d7ef241671"
AWWW_TAG="v0.12.1"
MATUGEN_TAG="v4.2.0"

usage() {
    cat <<'EOF'
Usage: bash scripts/build-binaries.sh [options]

Options:
  --out-dir <dir>   Output directory for tarball + SHA256SUMS.txt (default: ./dist)
  --work-dir <dir>  Build directory (default: temporary dir, cleaned up on exit)
  --skip-apt        Skip installing build dependencies via apt
  -h, --help        Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --out-dir)  OUT_DIR="$2"; shift 2 ;;
        --work-dir) WORK_DIR="$2"; shift 2 ;;
        --skip-apt) SKIP_APT=1; shift ;;
        -h|--help)  usage; exit 0 ;;
        *)          echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

CLEAN_WORK=0
if [[ -z "$WORK_DIR" ]]; then
    WORK_DIR="$(mktemp -d)"
    CLEAN_WORK=1
else
    mkdir -p "$WORK_DIR"
fi
trap '[[ "$CLEAN_WORK" -eq 1 ]] && rm -rf "$WORK_DIR"' EXIT

STAGE="$WORK_DIR/stage"
PREFIX="$STAGE/opt/hyprland-0.57.2"
BIN_OUT="$STAGE/bin"
SRC="$WORK_DIR/src"
mkdir -p "$PREFIX" "$BIN_OUT" "$SRC" "$OUT_DIR"

if [[ "$SKIP_APT" -eq 0 ]]; then
    echo "==> [build] Installing Ubuntu 26.04 build dependencies (requires sudo)..."
    sudo apt-get update
    sudo apt-get install -y \
        build-essential cmake ninja-build meson pkg-config git curl patchelf \
        cargo rustc scdoc \
        wayland-protocols libwayland-dev libdrm-dev libgbm-dev libegl-dev libgles-dev \
        libvulkan-dev glslang-tools spirv-tools \
        libxkbcommon-dev libinput-dev libseat-dev libudev-dev libdisplay-info-dev \
        libpixman-1-dev libcairo2-dev libpango1.0-dev libpugixml-dev \
        libtomlplusplus-dev liblua5.5-dev libmuparser-dev libzip-dev librsvg2-dev \
        libmagic-dev libspng-dev libwebp-dev libjpeg-dev libjxl-dev \
        libxcb1-dev libxcb-composite0-dev libxcb-ewmh-dev libxcb-icccm4-dev \
        libxcb-render-util0-dev libxcb-res0-dev libxcb-xfixes0-dev libxcb-xinput-dev \
        libxcb-errors-dev libxcb-dri3-dev libxcb-present-dev libxcb-shm0-dev \
        libxcursor-dev libxfixes-dev libei-dev libliftoff-dev \
        libsdbus-c++-dev libpam0g-dev libpipewire-0.3-dev libjemalloc-dev \
        libpolkit-gobject-1-dev libpolkit-agent-1-dev libmpv-dev liblz4-dev \
        qt6-base-dev qt6-declarative-dev qt6-declarative-private-dev \
        qt6-wayland-dev qt6-wayland-private-dev qt6-shadertools-dev \
        qt6-svg-dev libcli11-dev
fi

export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/share/pkgconfig:${PKG_CONFIG_PATH:-}"
export CMAKE_PREFIX_PATH="$PREFIX:${CMAKE_PREFIX_PATH:-}"
export PATH="$PREFIX/bin:$PATH"

clone_repo() {
    local url="$1" dir="$2" ref="${3:-}"
    if [[ -n "$ref" ]]; then
        git clone --depth 1 --branch "$ref" "$url" "$dir" 2>/dev/null || {
            git clone "$url" "$dir"
            git -C "$dir" checkout "$ref"
        }
    else
        git clone --depth 1 "$url" "$dir"
    fi
}

cmake_build() {
    local dir="$1"; shift
    cmake -S "$dir" -B "$dir/build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        "$@"
    cmake --build "$dir/build" -j "$JOBS"
    cmake --install "$dir/build"
}

echo "==> [build] 1/7 Building Hyprland ecosystem libraries..."
clone_repo https://github.com/hyprwm/hyprwayland-scanner.git "$SRC/hyprwayland-scanner"
cmake_build "$SRC/hyprwayland-scanner"

clone_repo https://github.com/hyprwm/hyprland-protocols.git "$SRC/hyprland-protocols"
meson setup "$SRC/hyprland-protocols/build" "$SRC/hyprland-protocols" --prefix="$PREFIX"
ninja -C "$SRC/hyprland-protocols/build" install

clone_repo https://github.com/hyprwm/hyprutils.git "$SRC/hyprutils" "$HYPRUTILS_TAG"
cmake_build "$SRC/hyprutils"

clone_repo https://github.com/hyprwm/hyprlang.git "$SRC/hyprlang" "$HYPRLANG_TAG"
cmake_build "$SRC/hyprlang"

clone_repo https://github.com/hyprwm/hyprwire.git "$SRC/hyprwire" "$HYPRWIRE_TAG"
cmake_build "$SRC/hyprwire"

clone_repo https://github.com/hyprwm/hyprgraphics.git "$SRC/hyprgraphics" "$HYPRGRAPHICS_TAG"
cmake_build "$SRC/hyprgraphics"

clone_repo https://github.com/hyprwm/hyprcursor.git "$SRC/hyprcursor" "$HYPRCURSOR_TAG"
cmake_build "$SRC/hyprcursor"

clone_repo https://github.com/hyprwm/aquamarine.git "$SRC/aquamarine" "$AQUAMARINE_TAG"
cmake_build "$SRC/aquamarine"

clone_repo https://github.com/hyprwm/hyprtoolkit.git "$SRC/hyprtoolkit" "$HYPRTOOLKIT_TAG"
cmake_build "$SRC/hyprtoolkit"

echo "==> [build] 2/7 Building Hyprland ${HYPRLAND_TAG}..."
clone_repo https://github.com/hyprwm/Hyprland.git "$SRC/Hyprland" "$HYPRLAND_TAG"
git -C "$SRC/Hyprland" submodule update --init --recursive --depth 1
cmake_build "$SRC/Hyprland" -DNO_SYSTEMD=OFF

echo "==> [build] 3/7 Building hypridle ${HYPRIDLE_TAG} & hyprsunset ${HYPRSUNSET_TAG}..."
clone_repo https://github.com/hyprwm/hypridle.git "$SRC/hypridle" "$HYPRIDLE_TAG"
cmake -S "$SRC/hypridle" -B "$SRC/hypridle/build" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$SRC/hypridle/build" -j "$JOBS"
install -m 0755 "$SRC/hypridle/build/hypridle" "$BIN_OUT/hypridle"

clone_repo https://github.com/hyprwm/hyprsunset.git "$SRC/hyprsunset" "$HYPRSUNSET_TAG"
cmake -S "$SRC/hyprsunset" -B "$SRC/hyprsunset/build" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$SRC/hyprsunset/build" -j "$JOBS"
install -m 0755 "$SRC/hyprsunset/build/hyprsunset" "$BIN_OUT/hyprsunset"

echo "==> [build] 4/7 Building Quickshell (${QUICKSHELL_REV})..."
clone_repo https://git.outfoxxed.me/quickshell/quickshell.git "$SRC/quickshell" "$QUICKSHELL_REV"
cmake -S "$SRC/quickshell" -B "$SRC/quickshell/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DDISTRIBUTOR="hyprland-lilzieus" \
    -DINSTALL_QML_PREFIX=lib/qt6/qml
cmake --build "$SRC/quickshell/build" -j "$JOBS"
install -m 0755 "$SRC/quickshell/build/src/quickshell" "$BIN_OUT/quickshell"

echo "==> [build] 5/7 Building awww ${AWWW_TAG} (GPL-3.0)..."
clone_repo https://codeberg.org/LGFae/awww.git "$SRC/awww" "$AWWW_TAG"
cargo build --manifest-path "$SRC/awww/Cargo.toml" --release
install -m 0755 "$SRC/awww/target/release/awww" "$BIN_OUT/awww"
install -m 0755 "$SRC/awww/target/release/awww-daemon" "$BIN_OUT/awww-daemon"

echo "==> [build] 6/7 Building matugen ${MATUGEN_TAG} (GPL-2.0)..."
clone_repo https://github.com/InioX/matugen.git "$SRC/matugen" "$MATUGEN_TAG"
cargo build --manifest-path "$SRC/matugen/Cargo.toml" --release
install -m 0755 "$SRC/matugen/target/release/matugen" "$BIN_OUT/matugen"

echo "==> [build] 7/7 Building mpvpaper (GPL-3.0)..."
clone_repo https://github.com/GhostNaN/mpvpaper.git "$SRC/mpvpaper"
meson setup "$SRC/mpvpaper/build" "$SRC/mpvpaper" --buildtype=release
ninja -C "$SRC/mpvpaper/build"
install -m 0755 "$SRC/mpvpaper/build/mpvpaper" "$BIN_OUT/mpvpaper"
install -m 0755 "$SRC/mpvpaper/build/mpvpaper-holder" "$BIN_OUT/mpvpaper-holder"

# Relocate RPATHs for portable $HOME/.local/opt/hyprland-0.57.2 layout
for f in "$PREFIX/bin"/*; do
    if [[ -f "$f" && ! -L "$f" ]] && readelf -h "$f" >/dev/null 2>&1; then
        patchelf --set-rpath '$ORIGIN/../lib' "$f"
    fi
done
for f in "$PREFIX/lib"/*.so*; do
    if [[ -f "$f" && ! -L "$f" ]] && readelf -h "$f" >/dev/null 2>&1; then
        patchelf --set-rpath '$ORIGIN' "$f"
    fi
done
patchelf --set-rpath '$ORIGIN/../opt/hyprland-0.57.2/lib' "$BIN_OUT/hyprsunset"

ARCHIVE_NAME="hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz"
tar -czf "$OUT_DIR/$ARCHIVE_NAME" -C "$STAGE" bin opt
(cd "$OUT_DIR" && sha256sum "$ARCHIVE_NAME" > SHA256SUMS.txt)

echo ""
echo "==> Done!"
echo "    Archive : $OUT_DIR/$ARCHIVE_NAME"
echo "    Checksum: $OUT_DIR/SHA256SUMS.txt"
cat "$OUT_DIR/SHA256SUMS.txt"
