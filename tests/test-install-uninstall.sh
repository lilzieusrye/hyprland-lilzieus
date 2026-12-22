#!/usr/bin/env bash
# End-to-end automated integration tests for install.sh, uninstall.sh, and scripts/doctor.sh
# inside isolated temporary $HOME directories (no sudo, no network, touches nothing in real $HOME).
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_BASE="$(mktemp -d)"
trap 'rm -rf "$TMP_BASE"' EXIT

PASSED=0
FAILED=0

pass() {
    PASSED=$((PASSED + 1))
    printf '  [PASS] %s\n' "$1"
}
fail() {
    FAILED=$((FAILED + 1))
    printf '  [FAIL] %s\n' "$1" >&2
}
assert_eq_file() {
    local a="$1" b="$2" msg="$3"
    if cmp -s "$a" "$b"; then
        pass "$msg"
    else
        fail "$msg (diff between $a and $b)"
    fi
}
assert_exists() {
    local p="$1" msg="$2"
    if [[ -e "$p" || -L "$p" ]]; then
        pass "$msg"
    else
        fail "$msg (missing: $p)"
    fi
}
assert_absent() {
    local p="$1" msg="$2"
    if [[ ! -e "$p" && ! -L "$p" ]]; then
        pass "$msg"
    else
        fail "$msg (still exists: $p)"
    fi
}

# Build a lightweight mock binary archive (valid executables + real SHA-256)
MOCK_STAGE="$TMP_BASE/mock-stage"
mkdir -p "$MOCK_STAGE/opt/hyprland-0.57.2/bin" "$MOCK_STAGE/opt/hyprland-0.57.2/lib" "$MOCK_STAGE/bin"
for b in Hyprland hyprctl start-hyprland; do
    printf '#!/bin/sh\nexit 0\n' > "$MOCK_STAGE/opt/hyprland-0.57.2/bin/$b"
    chmod +x "$MOCK_STAGE/opt/hyprland-0.57.2/bin/$b"
done
for b in quickshell awww awww-daemon hypridle hyprsunset matugen mpvpaper mpvpaper-holder; do
    printf '#!/bin/sh\nexit 0\n' > "$MOCK_STAGE/bin/$b"
    chmod +x "$MOCK_STAGE/bin/$b"
done
MOCK_ARCHIVE="$TMP_BASE/hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz"
tar -czf "$MOCK_ARCHIVE" -C "$MOCK_STAGE" bin opt
MOCK_SHA256="$(sha256sum "$MOCK_ARCHIVE" | awk '{print $1}')"

seed_fake_home() {
    local h="$1"
    mkdir -p "$h/.config/kitty" "$h/.config/fcitx5" "$h/.config/xdg-desktop-portal" \
             "$h/.config/systemd/user" "$h/.icons/default" "$h/.config/btop"
    printf 'export MY_CUSTOM_ZSH=1\n' > "$h/.zshrc"
    printf 'font_size 14.0\n' > "$h/.config/kitty/kitty.conf"
    printf 'character = ">"\n' > "$h/.config/starship.toml"
    printf 'color_theme = "default"\n' > "$h/.config/btop/btop.conf"
    printf '[Profile]\nCustom=yes\n' > "$h/.config/fcitx5/profile"
    printf '[preferred]\ndefault=gtk\n' > "$h/.config/xdg-desktop-portal/hyprland-portals.conf"
    printf '[Timer]\nOnUnitActiveSec=99m\n' > "$h/.config/systemd/user/wallpaper-random.timer"
    printf '[Icon Theme]\nInherits=Adwaita\n' > "$h/.icons/default/index.theme"
}

run_install() {
    local h="$1" sys="$2"; shift 2
    HOME="$h" \
    LILZIEUS_SKIP_APT=1 \
    LILZIEUS_NO_SUDO=1 \
    LILZIEUS_SKIP_SYSTEMCTL=1 \
    LILZIEUS_SKIP_OS_CHECK=1 \
    LILZIEUS_SKIP_THEME_APPLY=1 \
    LILZIEUS_SESSION_DIR="$sys" \
    LILZIEUS_BIN_ARCHIVE="$MOCK_ARCHIVE" \
    LILZIEUS_BIN_SHA256="$MOCK_SHA256" \
    bash "$REPO_ROOT/install.sh" "$@"
}

run_uninstall() {
    local h="$1" sys="$2"; shift 2
    HOME="$h" \
    LILZIEUS_NO_SUDO=1 \
    LILZIEUS_SKIP_SYSTEMCTL=1 \
    LILZIEUS_SESSION_DIR="$sys" \
    bash "$REPO_ROOT/uninstall.sh" "$@"
}

echo "==> Running install/uninstall integration tests..."

# ------------------------------------------------------------------
# TEST 1: Clean-machine guard in uninstall.sh
# ------------------------------------------------------------------
H1="$TMP_BASE/home1"; S1="$TMP_BASE/sys1"; mkdir -p "$H1" "$S1"
seed_fake_home "$H1"
cp -a "$H1" "$TMP_BASE/home1-orig"
if run_uninstall "$H1" "$S1" --yes >/dev/null 2>&1; then
    fail "Test 1: uninstall.sh must refuse to run on clean machine"
else
    pass "Test 1: uninstall.sh aborted on clean machine"
fi
assert_eq_file "$H1/.config/kitty/kitty.conf" "$TMP_BASE/home1-orig/.config/kitty/kitty.conf" \
    "Test 1: existing kitty.conf untouched"

# ------------------------------------------------------------------
# TEST 2: install.sh --dry-run modifies zero files
# ------------------------------------------------------------------
run_install "$H1" "$S1" --dry-run >/dev/null
assert_absent "$H1/.local/state/lilzieus/install-manifest.json" "Test 2: --dry-run creates no manifest"
assert_absent "$H1/.config/hypr" "Test 2: --dry-run creates no ~/.config/hypr"
assert_absent "$S1/hyprland-lilzieus.desktop" "Test 2: --dry-run creates no session file"

# ------------------------------------------------------------------
# TEST 3, 4, 5: Fresh install -> edit -> dry-run detect -> upgrade -> uninstall full restore
# ------------------------------------------------------------------
H3="$TMP_BASE/home3"; S3="$TMP_BASE/sys3"; mkdir -p "$H3" "$S3"
seed_fake_home "$H3"
cp -a "$H3" "$TMP_BASE/home3-orig"

run_install "$H3" "$S3" --yes --skip-wallpapers >/dev/null
assert_exists "$H3/.local/state/lilzieus/install-manifest.json" "Test 3: JSON manifest created"
assert_exists "$H3/.local/bin/quickshell" "Test 3: quickshell installed in ~/.local/bin (no root)"
assert_exists "$H3/.local/bin/qs" "Test 3: qs symlink installed in ~/.local/bin"
assert_exists "$S3/hyprland-lilzieus.desktop" "Test 3: GDM desktop entry created"

if python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["schema_version"]==2 and len(d["installed_hashes"])>20' \
    "$H3/.local/state/lilzieus/install-manifest.json"; then
    pass "Test 3: manifest schema v2 valid with >20 file SHA-256 hashes"
else
    fail "Test 3: manifest schema v2 invalid or missing hashes"
fi

if HOME="$H3" LILZIEUS_SESSION_DIR="$S3" bash "$REPO_ROOT/scripts/doctor.sh" --post-install --quiet; then
    pass "Test 3: scripts/doctor.sh --post-install passed"
else
    fail "Test 3: scripts/doctor.sh --post-install failed"
fi

ORIG_BACKUP_DIR="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["backup_dir"])' \
    "$H3/.local/state/lilzieus/install-manifest.json")"

# Simulate user editing a managed config file
printf '\n-- user custom edit\n' >> "$H3/.config/hypr/hyprland.lua"

# Test 4: uninstall --dry-run must detect user edit via SHA-256 without modifying disk
DRY_OUT="$(run_uninstall "$H3" "$S3" --dry-run)"
if grep -q ".config/hypr/hyprland.lua" <<< "$DRY_OUT"; then
    pass "Test 4: uninstall --dry-run detected SHA-256 edit in .config/hypr/hyprland.lua"
else
    fail "Test 4: uninstall --dry-run missed edit in .config/hypr/hyprland.lua"
fi
assert_exists "$H3/.config/hypr/hyprland.lua" "Test 4: --dry-run did not remove files"

# Test 5a: Upgrade preserves original first-install backup_dir
run_install "$H3" "$S3" --yes --skip-wallpapers >/dev/null
AFTER_UPGRADE_BACKUP_DIR="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["backup_dir"])' \
    "$H3/.local/state/lilzieus/install-manifest.json")"
if [[ "$ORIG_BACKUP_DIR" == "$AFTER_UPGRADE_BACKUP_DIR" && -n "$ORIG_BACKUP_DIR" ]]; then
    pass "Test 5: upgrade preserved original pre-install backup_dir"
else
    fail "Test 5: upgrade overwrote backup_dir ($ORIG_BACKUP_DIR vs $AFTER_UPGRADE_BACKUP_DIR)"
fi

# Edit again right before uninstall so we also test pre-uninstall safety archive
printf '\n-- edit before uninstall\n' >> "$H3/.config/hypr/hyprland.lua"

# Test 5b: Full uninstall restores EVERY original file byte-for-byte
run_uninstall "$H3" "$S3" --yes >/dev/null
assert_eq_file "$H3/.zshrc" "$TMP_BASE/home3-orig/.zshrc" "Test 5: .zshrc restored byte-for-byte"
assert_eq_file "$H3/.config/kitty/kitty.conf" "$TMP_BASE/home3-orig/.config/kitty/kitty.conf" "Test 5: kitty.conf restored byte-for-byte"
assert_eq_file "$H3/.config/fcitx5/profile" "$TMP_BASE/home3-orig/.config/fcitx5/profile" "Test 5: fcitx5/profile restored byte-for-byte"
assert_eq_file "$H3/.config/xdg-desktop-portal/hyprland-portals.conf" "$TMP_BASE/home3-orig/.config/xdg-desktop-portal/hyprland-portals.conf" "Test 5: portal conf restored byte-for-byte"
assert_eq_file "$H3/.config/systemd/user/wallpaper-random.timer" "$TMP_BASE/home3-orig/.config/systemd/user/wallpaper-random.timer" "Test 5: systemd timer restored byte-for-byte"
assert_eq_file "$H3/.icons/default/index.theme" "$TMP_BASE/home3-orig/.icons/default/index.theme" "Test 5: cursor index.theme restored byte-for-byte"
assert_absent "$H3/.config/hypr" "Test 5: created ~/.config/hypr removed"
assert_absent "$H3/.config/quickshell" "Test 5: created ~/.config/quickshell removed"
assert_absent "$H3/.local/bin/quickshell" "Test 5: ~/.local/bin/quickshell removed"
assert_absent "$S3/hyprland-lilzieus.desktop" "Test 5: GDM desktop entry removed"
if find "$H3/.local/share/lilzieus-backups" -path '*/pre-uninstall-*/home/.config/hypr/hyprland.lua' | grep -q .; then
    pass "Test 5: user-edited hyprland.lua archived in pre-uninstall safety backup"
else
    fail "Test 5: missing pre-uninstall safety archive of hyprland.lua"
fi

# ------------------------------------------------------------------
# TEST 6: --keep-shell and --no-vietnamese leave shell & fcitx5 untouched
# ------------------------------------------------------------------
H6="$TMP_BASE/home6"; S6="$TMP_BASE/sys6"; mkdir -p "$H6" "$S6"
seed_fake_home "$H6"
cp -a "$H6" "$TMP_BASE/home6-orig"

run_install "$H6" "$S6" --yes --keep-shell --no-vietnamese --skip-wallpapers >/dev/null
assert_eq_file "$H6/.zshrc" "$TMP_BASE/home6-orig/.zshrc" "Test 6: --keep-shell preserved .zshrc"
assert_eq_file "$H6/.config/kitty/kitty.conf" "$TMP_BASE/home6-orig/.config/kitty/kitty.conf" "Test 6: --keep-shell preserved kitty.conf"
assert_eq_file "$H6/.config/starship.toml" "$TMP_BASE/home6-orig/.config/starship.toml" "Test 6: --keep-shell preserved starship.toml"
assert_eq_file "$H6/.config/fcitx5/profile" "$TMP_BASE/home6-orig/.config/fcitx5/profile" "Test 6: --no-vietnamese preserved fcitx5"
assert_exists "$H6/.config/hypr/hyprland.lua" "Test 6: core Hyprland config still installed"

# ------------------------------------------------------------------
# TEST 7: uninstall.sh --keep-shared keeps installed shared configs
# ------------------------------------------------------------------
H7="$TMP_BASE/home7"; S7="$TMP_BASE/sys7"; mkdir -p "$H7" "$S7"
run_install "$H7" "$S7" --yes --skip-wallpapers >/dev/null
run_uninstall "$H7" "$S7" --yes --keep-shared >/dev/null
assert_absent "$H7/.config/hypr" "Test 7: --keep-shared removed ~/.config/hypr"
assert_exists "$H7/.zshrc" "Test 7: --keep-shared kept ~/.zshrc"
assert_exists "$H7/.config/kitty" "Test 7: --keep-shared kept ~/.config/kitty"
assert_exists "$H7/.config/fcitx5" "Test 7: --keep-shared kept ~/.config/fcitx5"

# ------------------------------------------------------------------
# TEST 8: uninstall.sh --purge removes all backups too
# ------------------------------------------------------------------
H8="$TMP_BASE/home8"; S8="$TMP_BASE/sys8"; mkdir -p "$H8" "$S8"
seed_fake_home "$H8"
run_install "$H8" "$S8" --yes --skip-wallpapers >/dev/null
run_uninstall "$H8" "$S8" --yes --purge >/dev/null
assert_absent "$H8/.local/share/lilzieus-backups" "Test 8: --purge removed ~/.local/share/lilzieus-backups"
assert_eq_file "$H8/.zshrc" "$TMP_BASE/home3-orig/.zshrc" "Test 8: --purge still restored original .zshrc before purging backups"

# ------------------------------------------------------------------
# TEST 9: Automatic ERR trap rollback on mid-install failure
# ------------------------------------------------------------------
H9="$TMP_BASE/home9"; S9="$TMP_BASE/sys9"; mkdir -p "$H9" "$S9"
seed_fake_home "$H9"
cp -a "$H9" "$TMP_BASE/home9-orig"
if LILZIEUS_TEST_FAIL_STEP=post_config run_install "$H9" "$S9" --yes --skip-wallpapers >/dev/null 2>&1; then
    fail "Test 9: fault-injected install should have exited non-zero"
else
    pass "Test 9: fault-injected install exited non-zero as expected"
fi
assert_eq_file "$H9/.zshrc" "$TMP_BASE/home9-orig/.zshrc" "Test 9: ERR rollback restored .zshrc"
assert_eq_file "$H9/.config/kitty/kitty.conf" "$TMP_BASE/home9-orig/.config/kitty/kitty.conf" "Test 9: ERR rollback restored kitty.conf"
assert_eq_file "$H9/.config/fcitx5/profile" "$TMP_BASE/home9-orig/.config/fcitx5/profile" "Test 9: ERR rollback restored fcitx5/profile"
assert_absent "$H9/.config/hypr" "Test 9: ERR rollback cleaned newly created ~/.config/hypr"
assert_absent "$H9/.local/state/lilzieus/install-manifest.json" "Test 9: ERR rollback left no partial manifest"

echo ""
echo "==> Integration test summary: ${PASSED} passed, ${FAILED} failed"
[[ "$FAILED" -eq 0 ]]
