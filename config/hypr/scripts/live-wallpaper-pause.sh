#!/usr/bin/env bash
# Pause mpvpaper (SIGSTOP) when on battery, Game Mode is on, or any visible
# workspace has a window (keeps Intel iGPU cool even in multi-monitor setups).
#
# Modes:
#   --once         Run a single state check (used by Hyprland Lua hooks & Quickshell)
#   --watch-power  Watch AC plug/unplug events via udevadm (default when no args)
export PATH="$HOME/.local/opt/hyprland-0.57.2/bin:$HOME/.local/bin:$PATH"

# shellcheck source=/dev/null
source "$HOME/.config/hypr/scripts/power-lib.sh"

LAST_LIVE="$HOME/.cache/lilzieus/last-live"
GAMEMODE_FILE="$HOME/.config/quickshell/state/gamemode.json"
WP_CFG="$HOME/.config/quickshell/state/wallpaper.json"

wp_pref() {
    local key="$1" def="$2"
    if [[ -r "$WP_CFG" ]] && command -v jq >/dev/null 2>&1; then
        jq -r --arg k "$key" --argjson d "$def" 'if has($k) then (.[$k] | tostring) else ($d | tostring) end' "$WP_CFG" 2>/dev/null || echo "$def"
    else
        echo "$def"
    fi
}

game_mode_on() {
    [[ -r "$GAMEMODE_FILE" ]] && grep -Eq '"on"[[:space:]]*:[[:space:]]*true' "$GAMEMODE_FILE"
}

update() {
    [[ -f "$LAST_LIVE" ]] || return 0
    pgrep -x mpvpaper >/dev/null || return 0

    local pause_bat pause_win
    pause_bat="$(wp_pref pauseOnBattery true)"
    pause_win="$(wp_pref pauseOnWindow true)"

    if game_mode_on || { [[ "$pause_bat" == "true" ]] && is_on_battery; }; then
        pkill -STOP -x mpvpaper 2>/dev/null || true
        return 0
    fi

    if [[ "$pause_win" != "true" ]]; then
        pkill -CONT -x mpvpaper 2>/dev/null || true
        return 0
    fi

    local should_pause
    should_pause=$(jq -n \
        --argjson mons "$(hyprctl -j monitors 2>/dev/null || echo '[]')" \
        --argjson wss  "$(hyprctl -j workspaces 2>/dev/null || echo '[]')" '
        [$mons[].activeWorkspace.id] as $act
        | ($act | length) > 0 and any($wss[]; ([.id] | inside($act)) and (.hasfullscreen or .windows > 0))' \
        2>/dev/null || echo false)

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
