#!/usr/bin/env bash
# Shared battery / AC detection helper for Hyprland scripts.
# Works across all Linux power_supply naming conventions (AC, AC0, ACAD, ADP1, desktops)
# and ignores peripheral HID device batteries (wireless mice/keyboards with scope=Device).
#
# Usage:
#   source "$HOME/.config/hypr/scripts/power-lib.sh"
#   if is_on_battery; then ... fi

is_on_battery() {
    local ps status
    for ps in /sys/class/power_supply/*; do
        [[ -r "$ps/type" && -r "$ps/status" ]] || continue
        [[ "$(<"$ps/type")" == "Battery" ]] || continue
        if [[ -r "$ps/scope" && "$(<"$ps/scope")" != "System" ]]; then
            continue
        fi
        status="$(<"$ps/status")"
        if [[ "$status" == "Discharging" ]]; then
            return 0
        fi
    done
    return 1
}

is_on_ac() {
    ! is_on_battery
}
