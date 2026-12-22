#!/usr/bin/env bash
# Reproducible source build script for hyprland-lilzieus binaries on Ubuntu 26.04 x86_64.
# Compiles Hyprland 0.57.2 (+ Hypr ecosystem libs), Quickshell 0.3.2, awww 0.12.1,
# matugen 4.2.0, hypridle v0.1.7, hyprsunset v0.4.0, and mpvpaper 1.9 from exact
# commit-SHA-pinned upstream sources in scripts/versions.env, verifies every checkout,
# locks Rust builds (--locked), and creates a deterministic tarball + SHA256SUMS.txt
# + BUILD_MANIFEST.json.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
VERSIONS_FILE="$SCRIPT_DIR/versions.env"

if [[ ! -f "$VERSIONS_FILE" ]]; then
    echo "Error: missing $VERSIONS_FILE" >&2
    exit 1
fi
# shellcheck source=versions.env
source "$VERSIONS_FILE"

OUT_DIR="$(pwd)/dist"
WORK_DIR=""
SKIP_APT=0
CHECK_PINS=0
JOBS="${JOBS:-$(nproc)}"
SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$SOURCE_DATE_EPOCH_DEFAULT}"
export SOURCE_DATE_EPOCH

usage() {
    cat <<'EOF'
Usage: bash scripts/build-binaries.sh [options]

Options:
  --out-dir <dir>   Output directory for tarball, SHA256SUMS.txt, BUILD_MANIFEST.json (default: ./dist)
  --work-dir <dir>  Build directory (default: temporary dir, cleaned up on exit)
  --skip-apt        Skip installing build dependencies via apt
  --check-pins      Validate that all 16 upstream repos have valid 40-char commit SHAs in versions.env and exit
  -h, --help        Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --out-dir)    OUT_DIR="$2"; shift 2 ;;
        --work-dir)   WORK_DIR="$2"; shift 2 ;;
        --skip-apt)   SKIP_APT=1; shift ;;
        --check-pins) CHECK_PINS=1; shift ;;
        -h|--help)    usage; exit 0 ;;
        *)            echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

REQUIRED_SHAS=(
    HYPRWAYLAND_SCANNER_SHA
    HYPRLAND_PROTOCOLS_SHA
    HYPRUTILS_SHA
    HYPRLANG_SHA
    HYPRWIRE_SHA
    HYPRGRAPHICS_SHA
    HYPRCURSOR_SHA
    AQUAMARINE_SHA
    HYPRTOOLKIT_SHA
    HYPRLAND_SHA
    HYPRIDLE_SHA
    HYPRSUNSET_SHA
    QUICKSHELL_SHA
    AWWW_SHA
    MATUGEN_SHA
    MPVPAPER_SHA
)

verify_pins() {
    local bad=0 var val
    for var in "${REQUIRED_SHAS[@]}"; do
        val="${!var:-}"
        if [[ ! "$val" =~ ^[0-9a-f]{40}$ ]]; then
            echo "FAIL: $var is missing or not a 40-char hex commit SHA (got: '$val')" >&2
            bad=1
        fi
    done
    if [[ "$bad" -ne 0 ]]; then
        exit 1
    fi
    echo "OK: all ${#REQUIRED_SHAS[@]} upstream commit SHAs in scripts/versions.env are valid."
}

verify_pins
if [[ "$CHECK_PINS" -eq 1 ]]; then
    exit 0
fi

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
        cargo rustc scdoc python3 \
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

# Clone and cryptographically verify exact commit SHA (rejects mutable/re-tagged refs)
clone_pinned() {
    local url="$1" dir="$2" ref="$3" expected_sha="$4"
    echo "    -> Cloning $url @ $ref (verifying $expected_sha)..."
    if ! git clone --depth 1 --branch "$ref" "$url" "$dir" 2>/dev/null; then
        git clone "$url" "$dir"
        git -C "$dir" checkout --detach "$expected_sha"
    fi
    local actual_sha
    actual_sha="$(git -C "$dir" rev-parse HEAD)"
    if [[ "$actual_sha" != "$expected_sha" ]]; then
        # Tag might have been moved or shallow checkout picked another ref; check out exact SHA or abort
        git -C "$dir" fetch --depth 1 origin "$expected_sha" 2>/dev/null || git -C "$dir" fetch origin
        git -C "$dir" checkout --detach "$expected_sha"
        actual_sha="$(git -C "$dir" rev-parse HEAD)"
    fi
    if [[ "$actual_sha" != "$expected_sha" ]]; then
        echo "SECURITY ERROR: $url HEAD ($actual_sha) != expected pin ($expected_sha)" >&2
        exit 1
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

echo "==> [build] 1/7 Building pinned Hyprland ecosystem libraries..."
clone_pinned https://github.com/hyprwm/hyprwayland-scanner.git "$SRC/hyprwayland-scanner" "$HYPRWAYLAND_SCANNER_TAG" "$HYPRWAYLAND_SCANNER_SHA"
cmake_build "$SRC/hyprwayland-scanner"

clone_pinned https://github.com/hyprwm/hyprland-protocols.git "$SRC/hyprland-protocols" "$HYPRLAND_PROTOCOLS_TAG" "$HYPRLAND_PROTOCOLS_SHA"
meson setup "$SRC/hyprland-protocols/build" "$SRC/hyprland-protocols" --prefix="$PREFIX"
ninja -C "$SRC/hyprland-protocols/build" install

clone_pinned https://github.com/hyprwm/hyprutils.git "$SRC/hyprutils" "$HYPRUTILS_TAG" "$HYPRUTILS_SHA"
cmake_build "$SRC/hyprutils"

clone_pinned https://github.com/hyprwm/hyprlang.git "$SRC/hyprlang" "$HYPRLANG_TAG" "$HYPRLANG_SHA"
cmake_build "$SRC/hyprlang"

clone_pinned https://github.com/hyprwm/hyprwire.git "$SRC/hyprwire" "$HYPRWIRE_TAG" "$HYPRWIRE_SHA"
cmake_build "$SRC/hyprwire"

clone_pinned https://github.com/hyprwm/hyprgraphics.git "$SRC/hyprgraphics" "$HYPRGRAPHICS_TAG" "$HYPRGRAPHICS_SHA"
cmake_build "$SRC/hyprgraphics"

clone_pinned https://github.com/hyprwm/hyprcursor.git "$SRC/hyprcursor" "$HYPRCURSOR_TAG" "$HYPRCURSOR_SHA"
cmake_build "$SRC/hyprcursor"

clone_pinned https://github.com/hyprwm/aquamarine.git "$SRC/aquamarine" "$AQUAMARINE_TAG" "$AQUAMARINE_SHA"
cmake_build "$SRC/aquamarine"

clone_pinned https://github.com/hyprwm/hyprtoolkit.git "$SRC/hyprtoolkit" "$HYPRTOOLKIT_TAG" "$HYPRTOOLKIT_SHA"
cmake_build "$SRC/hyprtoolkit"

echo "==> [build] 2/7 Building Hyprland ${HYPRLAND_TAG} (${HYPRLAND_SHA})..."
clone_pinned https://github.com/hyprwm/Hyprland.git "$SRC/Hyprland" "$HYPRLAND_TAG" "$HYPRLAND_SHA"
git -C "$SRC/Hyprland" submodule update --init --recursive --depth 1
cmake_build "$SRC/Hyprland" -DNO_SYSTEMD=OFF

echo "==> [build] 3/7 Building hypridle ${HYPRIDLE_TAG} & hyprsunset ${HYPRSUNSET_TAG}..."
clone_pinned https://github.com/hyprwm/hypridle.git "$SRC/hypridle" "$HYPRIDLE_TAG" "$HYPRIDLE_SHA"
cmake -S "$SRC/hypridle" -B "$SRC/hypridle/build" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$SRC/hypridle/build" -j "$JOBS"
install -m 0755 "$SRC/hypridle/build/hypridle" "$BIN_OUT/hypridle"

clone_pinned https://github.com/hyprwm/hyprsunset.git "$SRC/hyprsunset" "$HYPRSUNSET_TAG" "$HYPRSUNSET_SHA"
cmake -S "$SRC/hyprsunset" -B "$SRC/hyprsunset/build" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$SRC/hyprsunset/build" -j "$JOBS"
install -m 0755 "$SRC/hyprsunset/build/hyprsunset" "$BIN_OUT/hyprsunset"

echo "==> [build] 4/7 Building Quickshell ${QUICKSHELL_TAG} (${QUICKSHELL_SHA})..."
clone_pinned https://git.outfoxxed.me/quickshell/quickshell.git "$SRC/quickshell" "$QUICKSHELL_SHA" "$QUICKSHELL_SHA"
cmake -S "$SRC/quickshell" -B "$SRC/quickshell/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DDISTRIBUTOR="hyprland-lilzieus" \
    -DINSTALL_QML_PREFIX=lib/qt6/qml
cmake --build "$SRC/quickshell/build" -j "$JOBS"
install -m 0755 "$SRC/quickshell/build/src/quickshell" "$BIN_OUT/quickshell"

echo "==> [build] 5/7 Building awww ${AWWW_TAG} (GPL-3.0, --locked)..."
clone_pinned https://codeberg.org/LGFae/awww.git "$SRC/awww" "$AWWW_TAG" "$AWWW_SHA"
cargo build --manifest-path "$SRC/awww/Cargo.toml" --release --locked
install -m 0755 "$SRC/awww/target/release/awww" "$BIN_OUT/awww"
install -m 0755 "$SRC/awww/target/release/awww-daemon" "$BIN_OUT/awww-daemon"

echo "==> [build] 6/7 Building matugen ${MATUGEN_TAG} (GPL-2.0, --locked)..."
clone_pinned https://github.com/InioX/matugen.git "$SRC/matugen" "$MATUGEN_TAG" "$MATUGEN_SHA"
cargo build --manifest-path "$SRC/matugen/Cargo.toml" --release --locked
install -m 0755 "$SRC/matugen/target/release/matugen" "$BIN_OUT/matugen"

echo "==> [build] 7/7 Building mpvpaper ${MPVPAPER_TAG} (GPL-3.0)..."
clone_pinned https://github.com/GhostNaN/mpvpaper.git "$SRC/mpvpaper" "$MPVPAPER_TAG" "$MPVPAPER_SHA"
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

# Deterministic tarball (sorted entries, fixed mtime, root/0 ownership, gzip -n without timestamp)
ARCHIVE_NAME="hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz"
tar --sort=name \
    --mtime="@${SOURCE_DATE_EPOCH}" \
    --owner=0 --group=0 --numeric-owner \
    -cf - -C "$STAGE" bin opt \
    | gzip -n -9 > "$OUT_DIR/$ARCHIVE_NAME"

(cd "$OUT_DIR" && sha256sum "$ARCHIVE_NAME" > SHA256SUMS.txt)

# Emit machine-readable BUILD_MANIFEST.json for supply-chain auditing
python3 - "$OUT_DIR" "$ARCHIVE_NAME" "$STAGE" "$VERSIONS_FILE" <<'PYEOF'
import hashlib, json, os, platform, subprocess, sys
from pathlib import Path

out_dir = Path(sys.argv[1])
archive_name = sys.argv[2]
stage = Path(sys.argv[3])
versions_file = Path(sys.argv[4])

def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

def cmd_first_line(cmd):
    try:
        out = subprocess.check_output(cmd, stderr=subprocess.STDOUT, text=True)
        return out.splitlines()[0].strip() if out else ""
    except Exception:
        return ""

pins = {}
for line in versions_file.read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("#") or "=" not in line:
        continue
    k, v = line.split("=", 1)
    pins[k.strip()] = v.strip().strip('"').strip("'")

files = {}
for root, dirs, fns in os.walk(stage):
    dirs.sort()
    for fn in sorted(fns):
        fp = Path(root) / fn
        if fp.is_file() and not fp.is_symlink():
            files[fp.relative_to(stage).as_posix()] = sha256_file(fp)

def read_os_release():
    info = {}
    p = Path("/etc/os-release")
    if p.is_file():
        for line in p.read_text(errors="replace").splitlines():
            if "=" in line and not line.startswith("#"):
                k, v = line.split("=", 1)
                if k in ("ID", "VERSION_ID", "VERSION_CODENAME", "PRETTY_NAME"):
                    info[k] = v.strip().strip('"')
    return info

def read_build_packages():
    pkgs = {}
    try:
        out = subprocess.check_output(
            ["dpkg-query", "-W", "-f=${Package}\t${Version}\n"],
            stderr=subprocess.DEVNULL,
            text=True,
        )
        prefixes = ("gcc", "g++", "cmake", "meson", "ninja-build", "rustc", "cargo",
                    "patchelf", "wayland-protocols", "qt6-", "libqt6", "libwayland",
                    "libdrm", "libgbm", "libmpv", "libpipewire", "libpam", "libjemalloc",
                    "libxkbcommon", "libinput", "libseat", "libdisplay-info")
        for line in out.splitlines():
            if "\t" not in line:
                continue
            name, ver = line.split("\t", 1)
            if name.endswith("-dev") or name.startswith(prefixes):
                pkgs[name] = ver
    except Exception:
        pass
    return dict(sorted(pkgs.items()))

manifest = {
    "archive": archive_name,
    "archive_sha256": sha256_file(out_dir / archive_name),
    "source_date_epoch": int(os.environ.get("SOURCE_DATE_EPOCH", "0")),
    "arch": platform.machine(),
    "os_release": read_os_release(),
    "toolchains": {
        "gcc": cmd_first_line(["gcc", "--version"]),
        "g++": cmd_first_line(["g++", "--version"]),
        "cmake": cmd_first_line(["cmake", "--version"]),
        "meson": cmd_first_line(["meson", "--version"]),
        "ninja": cmd_first_line(["ninja", "--version"]),
        "rustc": cmd_first_line(["rustc", "--version"]),
        "cargo": cmd_first_line(["cargo", "--version"]),
    },
    "build_env_packages": read_build_packages(),
    "pins": pins,
    "staged_files_sha256": files,
}
(out_dir / "BUILD_MANIFEST.json").write_text(json.dumps(manifest, indent=2) + "\n")
PYEOF

echo ""
echo "==> Done!"
echo "    Archive : $OUT_DIR/$ARCHIVE_NAME"
echo "    Checksum: $OUT_DIR/SHA256SUMS.txt"
echo "    Manifest: $OUT_DIR/BUILD_MANIFEST.json"
cat "$OUT_DIR/SHA256SUMS.txt"
