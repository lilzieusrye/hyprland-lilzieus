#!/usr/bin/env bash
# Pause mpvpaper (SIGSTOP) when on battery, Game Mode is on, or every visible
# workspace is covered by at least one window (or has a fullscreen window).
#
# Modes:
#   --once         Run a single state check (used by Hyprland Lua hooks & Quickshell)
#   --watch-power  Watch AC plug/unplug events via udevadm (default when no args)
export PATH="$HOME/.local/opt/hyprland-0.57.2/bin:$HOME/.local/bin:$PATH"

LAST_LIVE="$HOME/.cache/lilzieus/last-live"
GAMEMODE_FILE="$HOME/.config/quickshell/state/gamemode.json"
AC_FILE="/sys/class/power_supply/AC/online"

on_battery() {
    [[ -r "$AC_FILE" && "$(<"$AC_FILE")" != "1" ]]
}

game_mode_on() {
    [[ -r "$GAMEMODE_FILE" ]] && grep -Eq '"on"[[:space:]]*:[[:space:]]*true' "$GAMEMODE_FILE"
}

update() {
    [[ -f "$LAST_LIVE" ]] || return 0
    pgrep -x mpvpaper >/dev/null || return 0

    if on_battery || game_mode_on; then
        pkill -STOP -x mpvpaper 2>/dev/null || true
        return 0
    fi

    local should_pause
    should_pause=$(jq -n \
        --argjson mons "$(hyprctl -j monitors 2>/dev/null || echo '[]')" \
        --argjson wss  "$(hyprctl -j workspaces 2>/dev/null || echo '[]')" '
        [$mons[].activeWorkspace.id] as $act
        | ($act | length) > 0 and (
            any($wss[]; .hasfullscreen and ([.id] | inside($act)))
            or
            all($act[]; . as $id | any($wss[]; .id == $id and .windows > 0))
        )' 2>/dev/null || echo false)

    if [[ "$should_pause" == true ]]; then
        pkill -STOP -x mpvpaper 2>/dev/null || true
    else
        pkill -CONT -x mpvpaper 2>/dev/null || true
    fi
}

if [[ "${1:-}" == "--once" ]]; then
    update
    exit 0
fi

# Single-instance guard for the power_supply watcher
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/live-wallpaper-pause.lock"
flock -n 9 || exit 0

update

# Watch AC plug/unplug events via udevadm (zero polling, no socat, minimal procs)
command -v udevadm >/dev/null 2>&1 || exit 0

while IFS= read -r line; do
    [[ "$line" == *"power_supply"* ]] || continue
    # Drain rapid burst of udev events from a single plug/unplug transition
    while IFS= read -r -t 0.15 _; do :; done
    [[ -f "$LAST_LIVE" ]] && update
done < <(udevadm monitor --udev --subsystem-match=power_supply 2>/dev/null)
