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
MOCK_ARCHIVE_DIR="$TMP_BASE/archive-no-sums"
mkdir -p "$MOCK_ARCHIVE_DIR"
MOCK_ARCHIVE="$MOCK_ARCHIVE_DIR/hyprland-lilzieus-binaries-ubuntu2604-x86_64.tar.gz"
tar -czf "$MOCK_ARCHIVE" -C "$MOCK_STAGE" bin opt
MOCK_SHA256="$(sha256sum "$MOCK_ARCHIVE" | awk '{print $1}')"

# Also prepare a sibling-SHA256SUMS archive dir for Test 12
MOCK_ARCHIVE_SUMS_DIR="$TMP_BASE/archive-with-sums"
mkdir -p "$MOCK_ARCHIVE_SUMS_DIR"
cp -a "$MOCK_ARCHIVE" "$MOCK_ARCHIVE_SUMS_DIR/"
(cd "$MOCK_ARCHIVE_SUMS_DIR" && sha256sum "$(basename "$MOCK_ARCHIVE")" > SHA256SUMS.txt)

seed_fake_home() {
    local h="$1" s="${2:-}"
    mkdir -p "$h/.config/kitty" "$h/.config/fcitx5" "$h/.config/xdg-desktop-portal" \
             "$h/.config/systemd/user" "$h/.icons/default" "$h/.config/btop" \
             "$h/.local/bin" "$h/.local/state/lilzieus"
    printf 'export MY_CUSTOM_ZSH=1\n' > "$h/.zshrc"
    printf 'font_size 14.0\n' > "$h/.config/kitty/kitty.conf"
    printf 'character = ">"\n' > "$h/.config/starship.toml"
    printf 'color_theme = "default"\n' > "$h/.config/btop/btop.conf"
    printf '[Profile]\nCustom=yes\n' > "$h/.config/fcitx5/profile"
    printf '[preferred]\ndefault=gtk\n' > "$h/.config/xdg-desktop-portal/hyprland-portals.conf"
    printf '[Timer]\nOnUnitActiveSec=99m\n' > "$h/.config/systemd/user/wallpaper-random.timer"
    printf '[Icon Theme]\nInherits=Adwaita\n' > "$h/.icons/default/index.theme"
    # Pre-existing user binary with same name as a managed binary + an unrelated user tool
    printf '#!/bin/sh\necho user-original-matugen\n' > "$h/.local/bin/matugen"
    printf '#!/bin/sh\necho user-unrelated-tool\n' > "$h/.local/bin/my-own-tool"
    chmod +x "$h/.local/bin/matugen" "$h/.local/bin/my-own-tool"
    # Pre-existing state.json
    printf '{"mode":"preset","preset":"custom-preexisting"}\n' > "$h/.local/state/lilzieus/state.json"
    if [[ -n "$s" ]]; then
        mkdir -p "$s"
        printf '[Desktop Entry]\nName=PreExistingSession\n' > "$s/hyprland-lilzieus.desktop"
    fi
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

echo "==> Running install/uninstall/rollback integration tests..."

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
# TEST 3, 4, 5: Fresh install (with pre-existing binary/state/session) -> edit -> upgrade -> retention -> full restore
# ------------------------------------------------------------------
H3="$TMP_BASE/home3"; S3="$TMP_BASE/sys3"; mkdir -p "$H3" "$S3"
seed_fake_home "$H3" "$S3"
cp -a "$H3" "$TMP_BASE/home3-orig"
cp -a "$S3" "$TMP_BASE/sys3-orig"

LILZIEUS_TEST_GROUPS_BEFORE="video" LILZIEUS_TEST_GROUPS_ADDED="i2c" \
    run_install "$H3" "$S3" --yes --skip-wallpapers >/dev/null

assert_exists "$H3/.local/state/lilzieus/install-manifest.json" "Test 3: JSON manifest v3 created"
assert_absent "$H3/.local/state/lilzieus/install-transaction.json" "Test 3: active transaction cleaned after commit"
assert_exists "$H3/.local/bin/quickshell" "Test 3: quickshell installed in ~/.local/bin (no root)"
assert_exists "$H3/.local/bin/qs" "Test 3: qs symlink installed in ~/.local/bin"
assert_exists "$S3/hyprland-lilzieus.desktop" "Test 3: GDM desktop entry installed"

if python3 - "$H3/.local/state/lilzieus/install-manifest.json" <<'PYEOF'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["schema_version"] == 3
assert d["status"] == "installed"
assert len(d["installed_hashes"]) > 20
assert ".local/bin/matugen" in d["backup_items"]
assert ".local/bin/quickshell" in d["created_items"]
assert ".local/opt/hyprland-0.57.2" in d["created_items"]
assert ".local/state/lilzieus/state.json" in d["backup_items"]
assert d["binary_provenance"]["verification"] == "explicit-env-sha256"
assert d["system_changes"]["groups_before"] == ["video"]
assert d["system_changes"]["groups_added"] == ["i2c"]
assert any(e["existed_before"] is True for e in d["sudo_managed"])
PYEOF
then
    pass "Test 3: manifest schema v3 tracks binaries, state.json, sudo_managed, groups & provenance"
else
    fail "Test 3: manifest schema v3 validation failed"
fi

if HOME="$H3" LILZIEUS_SESSION_DIR="$S3" bash "$REPO_ROOT/scripts/doctor.sh" --post-install --quiet; then
    pass "Test 3: scripts/doctor.sh --post-install passed"
else
    fail "Test 3: scripts/doctor.sh --post-install failed"
fi

ORIG_BACKUP_DIR="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["backup_dir"])' \
    "$H3/.local/state/lilzieus/install-manifest.json")"
assert_exists "$ORIG_BACKUP_DIR/metadata.json" "Test 3: pre-install backup metadata.json created"

# Simulate user editing a managed config file AND picking a custom theme in state.json
printf '\n-- user custom edit\n' >> "$H3/.config/hypr/hyprland.lua"
printf '{"mode":"preset","preset":"nord","mode_appearance":"light","wallpaper":"/tmp/my.png","colorgen":false}\n' \
    > "$H3/.local/state/lilzieus/state.json"
cp -a "$H3/.local/state/lilzieus/state.json" "$TMP_BASE/home3-user-state.json"

# Test 4: uninstall --dry-run detects user edit via SHA-256 without modifying disk
DRY_OUT="$(run_uninstall "$H3" "$S3" --dry-run)"
if grep -q ".config/hypr/hyprland.lua" <<< "$DRY_OUT"; then
    pass "Test 4: uninstall --dry-run detected SHA-256 edit in .config/hypr/hyprland.lua"
else
    fail "Test 4: uninstall --dry-run missed edit in .config/hypr/hyprland.lua"
fi
assert_exists "$H3/.config/hypr/hyprland.lua" "Test 4: --dry-run did not remove files"

# Test 5a: Two consecutive upgrades with retention=1 preserve original backup_dir AND user's state.json
LILZIEUS_KEEP_UPGRADE_BACKUPS=1 run_install "$H3" "$S3" --yes --skip-wallpapers >/dev/null
sleep 1
LILZIEUS_KEEP_UPGRADE_BACKUPS=1 run_install "$H3" "$S3" --yes --skip-wallpapers >/dev/null

AFTER_UPGRADE_BACKUP_DIR="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["backup_dir"])' \
    "$H3/.local/state/lilzieus/install-manifest.json")"
if [[ "$ORIG_BACKUP_DIR" == "$AFTER_UPGRADE_BACKUP_DIR" && -d "$ORIG_BACKUP_DIR" ]]; then
    pass "Test 5: upgrades preserved original pre-install backup_dir under retention policy"
else
    fail "Test 5: upgrade overwrote or evicted original backup_dir ($ORIG_BACKUP_DIR vs $AFTER_UPGRADE_BACKUP_DIR)"
fi
UPGRADE_COUNT="$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["upgrade_backups"]))' \
    "$H3/.local/state/lilzieus/install-manifest.json")"
if [[ "$UPGRADE_COUNT" -eq 1 ]]; then
    pass "Test 5: upgrade_backups retention kept exactly 1 recent upgrade backup"
else
    fail "Test 5: expected 1 retained upgrade backup, got $UPGRADE_COUNT"
fi
assert_eq_file "$H3/.local/state/lilzieus/state.json" "$TMP_BASE/home3-user-state.json" \
    "Test 5: upgrade preserved user's active state.json theme/wallpaper"

# Edit again right before uninstall so we also test pre-uninstall safety archive
printf '\n-- edit before uninstall\n' >> "$H3/.config/hypr/hyprland.lua"

# Test 5b: Full uninstall restores EVERY original file byte-for-byte (configs, binaries, state.json, GDM session)
run_uninstall "$H3" "$S3" --yes >/dev/null
assert_eq_file "$H3/.zshrc" "$TMP_BASE/home3-orig/.zshrc" "Test 5: .zshrc restored byte-for-byte"
assert_eq_file "$H3/.config/kitty/kitty.conf" "$TMP_BASE/home3-orig/.config/kitty/kitty.conf" "Test 5: kitty.conf restored byte-for-byte"
assert_eq_file "$H3/.config/fcitx5/profile" "$TMP_BASE/home3-orig/.config/fcitx5/profile" "Test 5: fcitx5/profile restored byte-for-byte"
assert_eq_file "$H3/.config/xdg-desktop-portal/hyprland-portals.conf" "$TMP_BASE/home3-orig/.config/xdg-desktop-portal/hyprland-portals.conf" "Test 5: portal conf restored byte-for-byte"
assert_eq_file "$H3/.config/systemd/user/wallpaper-random.timer" "$TMP_BASE/home3-orig/.config/systemd/user/wallpaper-random.timer" "Test 5: systemd timer restored byte-for-byte"
assert_eq_file "$H3/.icons/default/index.theme" "$TMP_BASE/home3-orig/.icons/default/index.theme" "Test 5: cursor index.theme restored byte-for-byte"
assert_eq_file "$H3/.local/bin/matugen" "$TMP_BASE/home3-orig/.local/bin/matugen" "Test 5: pre-existing ~/.local/bin/matugen restored byte-for-byte"
assert_eq_file "$H3/.local/bin/my-own-tool" "$TMP_BASE/home3-orig/.local/bin/my-own-tool" "Test 5: unrelated ~/.local/bin/my-own-tool untouched"
assert_eq_file "$H3/.local/state/lilzieus/state.json" "$TMP_BASE/home3-orig/.local/state/lilzieus/state.json" "Test 5: pre-existing state.json restored byte-for-byte"
assert_eq_file "$S3/hyprland-lilzieus.desktop" "$TMP_BASE/sys3-orig/hyprland-lilzieus.desktop" "Test 5: pre-existing GDM session restored byte-for-byte"
assert_absent "$H3/.config/hypr" "Test 5: created ~/.config/hypr removed"
assert_absent "$H3/.config/quickshell" "Test 5: created ~/.config/quickshell removed"
assert_absent "$H3/.local/bin/quickshell" "Test 5: created ~/.local/bin/quickshell removed"
assert_absent "$H3/.local/opt/hyprland-0.57.2" "Test 5: created ~/.local/opt/hyprland-0.57.2 removed"
assert_absent "$H3/.local/state/lilzieus/install-manifest.json" "Test 5: manifest removed"
if find "$H3/.local/share/lilzieus-backups" -path '*/pre-uninstall-*/home/.config/hypr/hyprland.lua' | grep -q .; then
    pass "Test 5: user-edited hyprland.lua archived in pre-uninstall safety backup"
else
    fail "Test 5: missing pre-uninstall safety archive of hyprland.lua"
fi
if find "$H3/.local/share/lilzieus-backups" -path '*/pre-uninstall-*/metadata.json' | grep -q .; then
    pass "Test 5: pre-uninstall backup metadata.json written"
else
    fail "Test 5: missing pre-uninstall metadata.json"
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
assert_absent "$S7/hyprland-lilzieus.desktop" "Test 7: created GDM session removed"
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
# TEST 9: Automatic ERR rollback across binary, config, and session stages
# ------------------------------------------------------------------
for stage in post_binaries post_config post_session; do
    H9="$TMP_BASE/home9-$stage"; S9="$TMP_BASE/sys9-$stage"; mkdir -p "$H9" "$S9"
    seed_fake_home "$H9" "$S9"
    cp -a "$H9" "$TMP_BASE/home9-$stage-orig"
    cp -a "$S9" "$TMP_BASE/sys9-$stage-orig"
    if LILZIEUS_TEST_FAIL_STEP="$stage" run_install "$H9" "$S9" --yes --skip-wallpapers >/dev/null 2>&1; then
        fail "Test 9 ($stage): fault-injected install must exit non-zero"
    else
        pass "Test 9 ($stage): fault-injected install exited non-zero"
    fi
    assert_eq_file "$H9/.local/bin/matugen" "$TMP_BASE/home9-$stage-orig/.local/bin/matugen" \
        "Test 9 ($stage): rollback restored ~/.local/bin/matugen"
    assert_eq_file "$H9/.zshrc" "$TMP_BASE/home9-$stage-orig/.zshrc" \
        "Test 9 ($stage): rollback restored .zshrc"
    assert_eq_file "$S9/hyprland-lilzieus.desktop" "$TMP_BASE/sys9-$stage-orig/hyprland-lilzieus.desktop" \
        "Test 9 ($stage): rollback restored GDM session file"
    assert_absent "$H9/.local/opt/hyprland-0.57.2" \
        "Test 9 ($stage): rollback removed created ~/.local/opt/hyprland-0.57.2"
    assert_absent "$H9/.config/hypr" \
        "Test 9 ($stage): rollback removed created ~/.config/hypr"
    assert_absent "$H9/.local/state/lilzieus/install-manifest.json" \
        "Test 9 ($stage): rollback left no partial manifest"
done

# ------------------------------------------------------------------
# TEST 10: Automatic SIGINT (Ctrl+C) and SIGTERM rollback
# ------------------------------------------------------------------
for sigstep in sigint_self sigterm_self; do
    H10="$TMP_BASE/home10-$sigstep"; S10="$TMP_BASE/sys10-$sigstep"; mkdir -p "$H10" "$S10"
    seed_fake_home "$H10"
    cp -a "$H10" "$TMP_BASE/home10-$sigstep-orig"
    if LILZIEUS_TEST_FAIL_STEP="$sigstep" run_install "$H10" "$S10" --yes --skip-wallpapers >/dev/null 2>&1; then
        fail "Test 10 ($sigstep): signal-interrupted install must exit non-zero"
    else
        pass "Test 10 ($sigstep): signal-interrupted install exited non-zero"
    fi
    assert_eq_file "$H10/.local/bin/matugen" "$TMP_BASE/home10-$sigstep-orig/.local/bin/matugen" \
        "Test 10 ($sigstep): signal rollback restored ~/.local/bin/matugen"
    assert_eq_file "$H10/.zshrc" "$TMP_BASE/home10-$sigstep-orig/.zshrc" \
        "Test 10 ($sigstep): signal rollback restored .zshrc"
    assert_absent "$H10/.config/hypr" \
        "Test 10 ($sigstep): signal rollback removed created ~/.config/hypr"
done

# ------------------------------------------------------------------
# TEST 11: Crash recovery (SIGKILL simulation) + doctor detection + idempotent double --recover
# ------------------------------------------------------------------
H11="$TMP_BASE/home11"; S11="$TMP_BASE/sys11"; mkdir -p "$H11" "$S11"
seed_fake_home "$H11"
cp -a "$H11" "$TMP_BASE/home11-orig"
if LILZIEUS_TEST_FAIL_STEP="crash_without_rollback" run_install "$H11" "$S11" --yes --skip-wallpapers >/dev/null 2>&1; then
    fail "Test 11: simulated crash must exit non-zero"
else
    pass "Test 11: simulated crash left interrupted transaction (status=installing)"
fi
if HOME="$H11" LILZIEUS_SESSION_DIR="$S11" bash "$REPO_ROOT/scripts/doctor.sh" --post-install --quiet >/dev/null 2>&1; then
    fail "Test 11: doctor.sh should fail on interrupted transaction"
else
    pass "Test 11: doctor.sh flagged interrupted transaction"
fi
run_uninstall "$H11" "$S11" --recover --yes >/dev/null
assert_eq_file "$H11/.local/bin/matugen" "$TMP_BASE/home11-orig/.local/bin/matugen" \
    "Test 11: --recover restored ~/.local/bin/matugen after hard crash"
assert_eq_file "$H11/.zshrc" "$TMP_BASE/home11-orig/.zshrc" \
    "Test 11: --recover restored .zshrc after hard crash"
assert_absent "$H11/.config/hypr" "Test 11: --recover cleaned partial ~/.config/hypr"
assert_absent "$H11/.local/opt/hyprland-0.57.2" "Test 11: --recover cleaned partial ~/.local/opt/hyprland-0.57.2"
# Run --recover a SECOND time to prove idempotency
if run_uninstall "$H11" "$S11" --recover --yes >/dev/null; then
    pass "Test 11: second --recover run succeeded idempotently"
else
    fail "Test 11: second --recover run failed"
fi

# ------------------------------------------------------------------
# TEST 12: Strict SHA-256 enforcement (bad hash / missing hash / sibling SHA256SUMS.txt)
# ------------------------------------------------------------------
H12="$TMP_BASE/home12"; S12="$TMP_BASE/sys12"; mkdir -p "$H12" "$S12"
seed_fake_home "$H12"
if HOME="$H12" LILZIEUS_SKIP_APT=1 LILZIEUS_NO_SUDO=1 LILZIEUS_SKIP_SYSTEMCTL=1 \
   LILZIEUS_SKIP_OS_CHECK=1 LILZIEUS_SKIP_THEME_APPLY=1 LILZIEUS_SESSION_DIR="$S12" \
   LILZIEUS_BIN_ARCHIVE="$MOCK_ARCHIVE" \
   LILZIEUS_BIN_SHA256="0000000000000000000000000000000000000000000000000000000000000000" \
   bash "$REPO_ROOT/install.sh" --yes --skip-wallpapers >/dev/null 2>&1; then
    fail "Test 12: bad SHA-256 must abort installation"
else
    pass "Test 12: bad SHA-256 aborted installation cleanly"
fi
assert_absent "$H12/.config/hypr" "Test 12: bad SHA-256 touched zero user files"

if HOME="$H12" LILZIEUS_SKIP_APT=1 LILZIEUS_NO_SUDO=1 LILZIEUS_SKIP_SYSTEMCTL=1 \
   LILZIEUS_SKIP_OS_CHECK=1 LILZIEUS_SKIP_THEME_APPLY=1 LILZIEUS_SESSION_DIR="$S12" \
   LILZIEUS_BIN_ARCHIVE="$MOCK_ARCHIVE" \
   bash "$REPO_ROOT/install.sh" --yes --skip-wallpapers >/dev/null 2>&1; then
    fail "Test 12: missing SHA-256 without --allow-unverified-local must abort"
else
    pass "Test 12: missing SHA-256 aborted cleanly without silent bypass"
fi

if HOME="$H12" LILZIEUS_SKIP_APT=1 LILZIEUS_NO_SUDO=1 LILZIEUS_SKIP_SYSTEMCTL=1 \
   LILZIEUS_SKIP_OS_CHECK=1 LILZIEUS_SKIP_THEME_APPLY=1 LILZIEUS_SESSION_DIR="$S12" \
   LILZIEUS_BIN_ARCHIVE="$MOCK_ARCHIVE_SUMS_DIR/$(basename "$MOCK_ARCHIVE")" \
   bash "$REPO_ROOT/install.sh" --yes --skip-wallpapers >/dev/null; then
    pass "Test 12: sibling SHA256SUMS.txt verified and installed cleanly"
else
    fail "Test 12: sibling SHA256SUMS.txt install failed"
fi

# ------------------------------------------------------------------
# TEST 13: Legacy v1.0 multiple backups select earliest (original pre-first-install)
# ------------------------------------------------------------------
H13="$TMP_BASE/home13"; S13="$TMP_BASE/sys13"; mkdir -p "$H13" "$S13"
mkdir -p "$H13/.local/opt/hyprland-0.57.2" "$H13/.config/hypr" "$H13/.config/kitty"
mkdir -p "$H13/.config-backup-lilzieus-20260101-010000/kitty" "$H13/.config-backup-lilzieus-20260202-020000/kitty"
printf 'original-first-install-kitty\n' > "$H13/.config-backup-lilzieus-20260101-010000/kitty/kitty.conf"
printf 'later-lilzieus-reinstall-kitty\n' > "$H13/.config-backup-lilzieus-20260202-020000/kitty/kitty.conf"
printf 'current-installed-kitty\n' > "$H13/.config/kitty/kitty.conf"
run_uninstall "$H13" "$S13" --yes >/dev/null
assert_eq_file "$H13/.config/kitty/kitty.conf" \
    "$H13/.config-backup-lilzieus-20260101-010000/kitty/kitty.conf" \
    "Test 13: legacy multi-backup restored earliest pre-first-install kitty.conf"

# ------------------------------------------------------------------
# TEST 14: Migration from legacy v1 install-manifest.env -> v3 JSON manifest
# ------------------------------------------------------------------
H14="$TMP_BASE/home14"; S14="$TMP_BASE/sys14"; mkdir -p "$H14" "$S14"
mkdir -p "$H14/.local/state/lilzieus" "$H14/.local/share/lilzieus-backups/v1-orig/home/.config/kitty" "$H14/.local/bin"
printf 'v1-orig-kitty\n' > "$H14/.local/share/lilzieus-backups/v1-orig/home/.config/kitty/kitty.conf"
printf '#!/bin/sh\necho old-v1-qs\n' > "$H14/.local/bin/quickshell"
cat > "$H14/.local/state/lilzieus/install-manifest.env" <<EOF
INSTALLED_AT="20260101-000000"
BACKUP_DIR="$H14/.local/share/lilzieus-backups/v1-orig"
BACKUP_ITEMS=('.config/kitty')
CREATED_ITEMS=('.config/hypr')
EOF
run_install "$H14" "$S14" --yes --skip-wallpapers >/dev/null
assert_absent "$H14/.local/state/lilzieus/install-manifest.env" "Test 14: legacy .env manifest migrated & removed"
assert_exists "$H14/.local/state/lilzieus/install-manifest.json" "Test 14: v3 JSON manifest written after v1 migration"
run_uninstall "$H14" "$S14" --yes >/dev/null
assert_eq_file "$H14/.config/kitty/kitty.conf" \
    "$H14/.local/share/lilzieus-backups/v1-orig/home/.config/kitty/kitty.conf" \
    "Test 14: uninstall after v1->v3 migration restored v1 original kitty.conf"
assert_absent "$H14/.local/bin/quickshell" \
    "Test 14: uninstall after v1->v3 migration removed legacy-owned quickshell"

# ------------------------------------------------------------------
# TEST 15: App profiles written into XDG_CONFIG_HOME (~/.local/share/lilzieus-session/config)
#          survive upgrade, conflict, and uninstall (even with --purge)
# ------------------------------------------------------------------
H15="$TMP_BASE/home15"; S15="$TMP_BASE/sys15"; mkdir -p "$H15" "$S15"
seed_fake_home "$H15"
run_install "$H15" "$S15" --yes --skip-wallpapers >/dev/null

# Simulate a newly installed browser & hidden dotfile created inside session XDG_CONFIG_HOME
mkdir -p "$H15/.local/share/lilzieus-session/config/zen-browser/Default"
printf '{"bookmarks":["https://kma.edu.vn"]}\n' > "$H15/.local/share/lilzieus-session/config/zen-browser/Default/Bookmarks"
printf 'session_token=keep_me\n' > "$H15/.local/share/lilzieus-session/config/.my-cli-rc"
cp -a "$H15/.local/share/lilzieus-session/config/zen-browser/Default/Bookmarks" "$TMP_BASE/h15-bookmarks.orig"
cp -a "$H15/.local/share/lilzieus-session/config/.my-cli-rc" "$TMP_BASE/h15-clirc.orig"

# Upgrade must migrate both to ~/.config and link them back into lilzieus-session/config
run_install "$H15" "$S15" --yes --skip-wallpapers >/dev/null
assert_eq_file "$H15/.config/zen-browser/Default/Bookmarks" "$TMP_BASE/h15-bookmarks.orig" \
    "Test 15: upgrade migrated new browser profile from lilzieus-session/config to ~/.config"
assert_eq_file "$H15/.config/.my-cli-rc" "$TMP_BASE/h15-clirc.orig" \
    "Test 15: upgrade migrated hidden dotfile from lilzieus-session/config to ~/.config"
if [[ -L "$H15/.local/share/lilzieus-session/config/zen-browser" ]]; then
    pass "Test 15: upgrade linked ~/.config/zen-browser back into session XDG_CONFIG_HOME"
else
    fail "Test 15: expected symlink in session XDG_CONFIG_HOME for zen-browser after upgrade"
fi

# Now simulate another new app created before uninstall + a conflict where ~/.config/<app> also exists
mkdir -p "$H15/.local/share/lilzieus-session/config/fresh-app"
printf 'user_profile_data=42\n' > "$H15/.local/share/lilzieus-session/config/fresh-app/profile.ini"
cp -a "$H15/.local/share/lilzieus-session/config/fresh-app/profile.ini" "$TMP_BASE/h15-fresh.orig"

rm -f "$H15/.local/share/lilzieus-session/config/conflict-app"
mkdir -p "$H15/.config/conflict-app" "$H15/.local/share/lilzieus-session/config/conflict-app"
printf 'gnome_side=1\n' > "$H15/.config/conflict-app/cfg.ini"
printf 'hypr_side=2\n' > "$H15/.local/share/lilzieus-session/config/conflict-app/cfg.ini"
cp -a "$H15/.config/conflict-app/cfg.ini" "$TMP_BASE/h15-gnome-conflict.orig"
cp -a "$H15/.local/share/lilzieus-session/config/conflict-app/cfg.ini" "$TMP_BASE/h15-hypr-conflict.orig"

DRY15="$(run_uninstall "$H15" "$S15" --dry-run)"
if grep -q "fresh-app -> ~/.config/fresh-app" <<< "$DRY15"; then
    pass "Test 15: uninstall --dry-run previews app data migration to ~/.config"
else
    fail "Test 15: uninstall --dry-run did not report fresh-app migration"
fi

# Even with --purge, zero user app data may be lost
run_uninstall "$H15" "$S15" --yes --purge >/dev/null
assert_absent "$H15/.local/share/lilzieus-session" "Test 15: lilzieus-session directory removed on uninstall"
assert_eq_file "$H15/.config/zen-browser/Default/Bookmarks" "$TMP_BASE/h15-bookmarks.orig" \
    "Test 15: zen-browser profile survived uninstall --purge"
assert_eq_file "$H15/.config/.my-cli-rc" "$TMP_BASE/h15-clirc.orig" \
    "Test 15: hidden dotfile config survived uninstall --purge"
assert_eq_file "$H15/.config/fresh-app/profile.ini" "$TMP_BASE/h15-fresh.orig" \
    "Test 15: post-install app profile migrated to ~/.config on uninstall --purge"
assert_eq_file "$H15/.config/conflict-app/cfg.ini" "$TMP_BASE/h15-gnome-conflict.orig" \
    "Test 15: existing ~/.config/conflict-app untouched"
CONFLICT_SAVED="$(find "$H15/.config" -maxdepth 2 -path '*/conflict-app.lilzieus-session-*/cfg.ini' | head -n1 || true)"
if [[ -n "$CONFLICT_SAVED" ]] && cmp -s "$CONFLICT_SAVED" "$TMP_BASE/h15-hypr-conflict.orig"; then
    pass "Test 15: conflicting session app data preserved alongside ~/.config without overwrite"
else
    fail "Test 15: conflicting session app data lost or corrupted"
fi

echo ""
echo "==> Integration test summary: ${PASSED} passed, ${FAILED} failed"
[[ "$FAILED" -eq 0 ]]
