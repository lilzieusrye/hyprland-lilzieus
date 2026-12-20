#!/usr/bin/env bash
# Pause mpvpaper (SIGSTOP) when on battery OR when every visible workspace
# is covered by at least one window (or has a fullscreen window).
export PATH="$HOME/.local/opt/hyprland-0.57.2/bin:$HOME/.local/bin:$PATH"

on_battery() {
    local ac="/sys/class/power_supply/AC/online"
    [[ -r "$ac" && "$(<"$ac")" != "1" ]]
}

game_mode_on() {
    local gm="$HOME/.config/quickshell/state/gamemode.json"
    [[ -r "$gm" ]] && grep -Eq '"on"[[:space:]]*:[[:space:]]*true' "$gm"
}

update() {
    [[ -f "$HOME/.cache/lilzieus/last-live" ]] || return 0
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

update

# Watch AC plug/unplug events via udevadm (zero polling)
if command -v udevadm >/dev/null 2>&1; then
    (
        udevadm monitor --udev --subsystem-match=power_supply 2>/dev/null \
        | while read -r line; do
            [[ "$line" == *"power_supply"* ]] && update
        done
    ) &
    udev_pid=$!
    trap 'kill "$udev_pid" 2>/dev/null || true' EXIT
fi

# Watch Hyprland window/workspace events
sock="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
socat -U - "UNIX-CONNECT:$sock" | while read -r line; do
    case "${line%%>>*}" in
        fullscreen|workspacev2|focusedmonv2|openwindow|closewindow|movewindow|monitoradded|monitorremoved)
            update ;;
    esac
done
