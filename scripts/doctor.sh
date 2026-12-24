#!/usr/bin/env bash
# Post-install and runtime health verifier for hyprland-lilzieus.
set -euo pipefail

POST_INSTALL=0
QUIET=0
SESSION_DIR="${LILZIEUS_SESSION_DIR:-/usr/share/wayland-sessions}"

usage() {
    cat <<'EOF'
Usage: bash scripts/doctor.sh [options]

Options:
  --post-install  Skip live Hyprland/Quickshell runtime checks (used right after install.sh)
  --quiet         Only print warnings and failures
  -h, --help      Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --post-install) POST_INSTALL=1; shift ;;
        --quiet)        QUIET=1; shift ;;
        -h|--help)      usage; exit 0 ;;
        *)              echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

PASS=0
WARN=0
FAIL=0

ok() {
    PASS=$((PASS + 1))
    if [[ "$QUIET" -eq 0 ]]; then
        printf '  [PASS] %s\n' "$1"
    fi
}
warn() {
    WARN=$((WARN + 1))
    printf '  [WARN] %s\n' "$1"
}
fail() {
    FAIL=$((FAIL + 1))
    printf '  [FAIL] %s\n' "$1"
}

check_exec() {
    local label="$1" path="$2"
    if [[ -x "$path" ]]; then
        ok "$label ($path)"
    else
        fail "$label missing or not executable: $path"
    fi
}

check_cmd() {
    local cmd="$1" severity="${2:-fail}"
    if command -v "$cmd" >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/$cmd" ]]; then
        ok "command available: $cmd"
    elif [[ "$severity" == "warn" ]]; then
        warn "optional command not found: $cmd"
    else
        fail "required command not found: $cmd"
    fi
}

echo "==> Hyprland lilzieus Doctor"

# 1. Core binaries
check_exec "Hyprland binary" "$HOME/.local/opt/hyprland-0.57.2/bin/Hyprland"
check_exec "hyprctl binary" "$HOME/.local/opt/hyprland-0.57.2/bin/hyprctl"
check_exec "Session launcher" "$HOME/.local/bin/hyprland-0.57.2"
if [[ -x "$HOME/.local/bin/quickshell" ]]; then
    ok "quickshell binary ($HOME/.local/bin/quickshell)"
elif command -v quickshell >/dev/null 2>&1; then
    warn "quickshell found outside ~/.local/bin ($(command -v quickshell))"
else
    fail "quickshell binary not found"
fi
if [[ -x "$HOME/.local/bin/qs" ]] || command -v qs >/dev/null 2>&1; then
    ok "qs symlink available"
else
    fail "qs command not found"
fi

for b in awww awww-daemon hypridle hyprsunset matugen mpvpaper; do
    check_exec "$b" "$HOME/.local/bin/$b"
done

for cmd in jq python3 curl; do
    check_cmd "$cmd" fail
done
for cmd in cliphist grim slurp wl-copy brightnessctl playerctl; do
    check_cmd "$cmd" warn
done

# 2. Dynamic libraries (only check ELF binaries)
ldd_errors=0
for bin in \
    "$HOME/.local/opt/hyprland-0.57.2/bin/Hyprland" \
    "$HOME/.local/opt/hyprland-0.57.2/bin/hyprctl" \
    "$HOME/.local/bin/quickshell" \
    "$HOME/.local/bin/hypridle" \
    "$HOME/.local/bin/hyprsunset" \
    "$HOME/.local/bin/mpvpaper"; do
    [[ -f "$bin" ]] || continue
    if readelf -h "$bin" >/dev/null 2>&1; then
        if ldd "$bin" 2>/dev/null | grep -q "not found"; then
            fail "missing shared libraries for $bin"
            ldd_errors=1
        fi
    fi
done
if [[ "$ldd_errors" -eq 0 ]]; then
    ok "shared library links (ldd)"
fi

# 3. Config, state & session isolation
for f in \
    "$HOME/.config/hypr/hyprland.lua" \
    "$HOME/.config/hypr/keybinds.lua" \
    "$HOME/.config/hypr/scripts/power-lib.sh" \
    "$HOME/.config/quickshell/shell.qml" \
    "$HOME/.config/quickshell/state/binds.lua" \
    "$HOME/.local/share/lilzieus-session/dconf-profile" \
    "$HOME/.local/share/lilzieus-session/config/gtk-3.0/settings.ini" \
    "$HOME/.local/share/lilzieus-session/config/gtk-4.0/settings.ini"; do
    if [[ -f "$f" ]]; then
        ok "file present: ${f#"$HOME"/}"
    else
        fail "missing file: ${f#"$HOME"/}"
    fi
done

# Validate JSON state files & manifest
json_ok=1
for jf in "$HOME/.local/state/lilzieus/install-manifest.json" \
          "$HOME/.local/state/lilzieus/state.json" \
          "$HOME/.config/quickshell/state/"*.json; do
    [[ -f "$jf" ]] || continue
    if ! python3 -m json.tool "$jf" >/dev/null 2>&1; then
        fail "invalid JSON: ${jf#"$HOME"/}"
        json_ok=0
    fi
done
if [[ "$json_ok" -eq 1 ]]; then
    ok "JSON config & manifest files valid"
fi

# Transaction journal & manifest status check
TX_FILE="$HOME/.local/state/lilzieus/install-transaction.json"
if [[ -f "$TX_FILE" ]]; then
    tx_st="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$TX_FILE" 2>/dev/null || echo "invalid")"
    if [[ "$tx_st" == "installing" || "$tx_st" == "failed" ]]; then
        fail "interrupted installation transaction ($TX_FILE, status=$tx_st) — run ./uninstall.sh --recover"
    fi
fi
MANIFEST_FILE="$HOME/.local/state/lilzieus/install-manifest.json"
if [[ -f "$MANIFEST_FILE" ]]; then
    m_st="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("status","installed") if int(d.get("schema_version",0))>=3 else "installed")' "$MANIFEST_FILE" 2>/dev/null || echo "invalid")"
    if [[ "$m_st" == "installed" ]]; then
        ok "install manifest state (status=installed)"
    else
        fail "install manifest status unexpected: $m_st"
    fi
fi

# GDM Wayland desktop entry
DESKTOP_FILE="$SESSION_DIR/hyprland-lilzieus.desktop"
if [[ -f "$DESKTOP_FILE" ]]; then
    if grep -q "__HOME__" "$DESKTOP_FILE"; then
        fail "unsubstituted __HOME__ placeholder in $DESKTOP_FILE"
    else
        ok "GDM session entry ($DESKTOP_FILE)"
    fi
else
    fail "missing GDM session entry: $DESKTOP_FILE"
fi

# 4. Script execute bits
non_exec=0
for dir in "$HOME/.config/hypr/scripts" "$HOME/.config/lilzieus/bin" "$HOME/.config/quickshell/scripts"; do
    [[ -d "$dir" ]] || continue
    for f in "$dir"/*; do
        [[ -f "$f" ]] || continue
        case "$(basename "$f")" in
            *-lib.sh) continue ;;
        esac
        case "$f" in
            *.sh|*.py)
                if [[ ! -x "$f" ]]; then
                    warn "script missing +x: ${f#"$HOME"/}"
                    non_exec=1
                fi
                ;;
        esac
    done
done
if [[ "$non_exec" -eq 0 ]]; then
    ok "helper script execute permissions"
fi

# 5. Groups check (informational warning)
user_groups="$(id -Gn 2>/dev/null || true)"
for grp in video i2c; do
    if getent group "$grp" >/dev/null 2>&1; then
        if grep -qw "$grp" <<< "$user_groups"; then
            ok "user in group '$grp'"
        else
            warn "user not yet active in group '$grp' (log out & log back in if just installed)"
        fi
    fi
done

# 6. Live runtime checks (when inside Hyprland and not --post-install)
if [[ "$POST_INSTALL" -eq 0 && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    hyprctl_bin="$HOME/.local/opt/hyprland-0.57.2/bin/hyprctl"
    [[ -x "$hyprctl_bin" ]] || hyprctl_bin="$(command -v hyprctl || true)"
    if [[ -n "$hyprctl_bin" ]]; then
        errs="$("$hyprctl_bin" configerrors 2>/dev/null || true)"
        if [[ -z "$errs" ]]; then
            ok "Hyprland configerrors empty"
        else
            fail "Hyprland configerrors: $errs"
        fi
    fi

    qs_bin="$HOME/.local/bin/qs"
    [[ -x "$qs_bin" ]] || qs_bin="$(command -v qs || true)"
    if [[ -n "$qs_bin" ]]; then
        if "$qs_bin" ipc show >/dev/null 2>&1; then
            ok "Quickshell IPC responsive"
            if "$qs_bin" ipc show 2>/dev/null | awk '/^target lock$/{f=1; next} /^target /{f=0} f' | grep -qE "function (unlock|toggle)\("; then
                fail "SECURITY: Lock IPC exposes unlock/toggle!"
            else
                ok "Lock IPC hardened (no unlock/toggle)"
            fi
        else
            warn "Quickshell IPC did not respond (shell may not be running)"
        fi
    fi
fi

echo "==> Doctor summary: ${PASS} passed, ${WARN} warning(s), ${FAIL} failed"
[[ "$FAIL" -eq 0 ]]
