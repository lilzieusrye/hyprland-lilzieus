#!/usr/bin/env bash
# Smart brightness helper: uses brightnessctl on laptop panel (eDP-*)
# and ddcutil (DDC/CI) on external monitors (HDMI-*, DP-*) when available.
# Caches the I2C bus per monitor (~4x faster than full bus probing).
# Usage:
#   brightness.sh up [step]
#   brightness.sh down [step]
#   brightness.sh set <pct>
#   brightness.sh get
#   brightness.sh dim [pct]
#   brightness.sh restore

set -u
export PATH="$HOME/.local/opt/hyprland-0.57.2/bin:$HOME/.local/bin:$PATH"

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/lilzieus"
DDC_CACHE="$CACHE_DIR/ddc-brightness"
DDC_SAVED="$CACHE_DIR/ddc-saved"
LOCK_FILE="/tmp/lilzieus-ddc.lock"
mkdir -p "$CACHE_DIR"

focused_monitor() {
    hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null | head -n1
}

has_ddc() {
    command -v ddcutil >/dev/null 2>&1 || return 1
    for dev in /dev/i2c-*; do
        [[ -r "$dev" && -w "$dev" ]] && return 0
    done
    return 1
}

ddc_detect_bus() {
    local target_mon="${1:-}"
    local bus=""
    bus=$(ddcutil detect --brief 2>/dev/null | awk -v mon="$target_mon" '
        /^Display [0-9]+/ { in_valid = 1; cur_bus = ""; next }
        /^Invalid display/ { in_valid = 0; cur_bus = ""; next }
        in_valid && /I2C bus:/ {
            if (match($0, /i2c-([0-9]+)/, m)) {
                cur_bus = m[1]
                if (first_bus == "") first_bus = cur_bus
            }
        }
        in_valid && /DRM connector:/ && mon != "" && cur_bus != "" {
            if ($0 ~ ("-" mon "$")) {
                print cur_bus
                found = 1
                exit
            }
        }
        END {
            if (!found && first_bus != "") print first_bus
        }
    ')
    if [[ "$bus" =~ ^[0-9]+$ ]]; then
        printf '%s\n' "$bus" > "$CACHE_DIR/ddc-bus-${target_mon:-default}"
        printf '%s\n' "$bus"
        return 0
    fi
    return 1
}

ddc_bus_for() {
    local target_mon="${1:-default}"
    local bus_file="$CACHE_DIR/ddc-bus-${target_mon}"
    local bus=""
    if [[ -r "$bus_file" ]]; then
        bus="$(<"$bus_file")"
        if [[ "$bus" =~ ^[0-9]+$ && -r "/dev/i2c-$bus" && -w "/dev/i2c-$bus" ]]; then
            printf '%s\n' "$bus"
            return 0
        fi
    fi
    ddc_detect_bus "$target_mon"
}

ddc_exec() {
    local mon_name="$1"
    shift
    local bus=""
    bus="$(ddc_bus_for "$mon_name" 2>/dev/null || true)"
    if [[ "$bus" =~ ^[0-9]+$ ]]; then
        if ddcutil --bus "$bus" --sleep-multiplier 0.1 "$@" 2>/dev/null; then
            return 0
        fi
        # Bus may have shifted after hotplug: re-detect once
        local new_bus=""
        new_bus="$(ddc_detect_bus "$mon_name" 2>/dev/null || true)"
        if [[ "$new_bus" =~ ^[0-9]+$ && "$new_bus" != "$bus" ]]; then
            ddcutil --bus "$new_bus" --sleep-multiplier 0.1 "$@" 2>/dev/null && return 0
        fi
    fi
    ddcutil --sleep-multiplier 0.1 "$@" 2>/dev/null
}

ddc_get() {
    local val
    val=$(ddc_exec "$mon" getvcp 10 --brief | awk '{print $4}')
    if [[ "$val" =~ ^[0-9]+$ ]]; then
        printf '%s\n' "$val" > "$DDC_CACHE"
        printf '%s\n' "$val"
        return 0
    fi
    if [[ -r "$DDC_CACHE" ]]; then
        cat "$DDC_CACHE"
        return 0
    fi
    return 1
}

ddc_set() {
    local target="$1"
    (( target < 1 )) && target=1
    (( target > 100 )) && target=100
    (
        flock -w 2 9 || exit 0
        if ddc_exec "$mon" setvcp 10 "$target" >/dev/null; then
            printf '%s\n' "$target" > "$DDC_CACHE"
        fi
    ) 9>"$LOCK_FILE"
}

ddc_step() {
    local dir="$1" step="${2:-5}"
    (
        flock -w 2 9 || exit 0
        local cur=""
        if [[ -r "$DDC_CACHE" ]]; then
            cur="$(<"$DDC_CACHE")"
        fi
        if [[ ! "$cur" =~ ^[0-9]+$ ]]; then
            cur=$(ddc_exec "$mon" getvcp 10 --brief | awk '{print $4}')
        fi
        if [[ ! "$cur" =~ ^[0-9]+$ ]]; then
            ddc_exec "$mon" setvcp 10 "$dir" "$step" >/dev/null || true
            exit 0
        fi
        local next
        if [[ "$dir" == "+" ]]; then
            next=$(( cur + step ))
        else
            next=$(( cur - step ))
        fi
        (( next < 1 )) && next=1
        (( next > 100 )) && next=100
        if ddc_exec "$mon" setvcp 10 "$next" >/dev/null; then
            printf '%s\n' "$next" > "$DDC_CACHE"
        fi
    ) 9>"$LOCK_FILE"
}

mon="$(focused_monitor)"
use_ddc=false
if [[ -n "$mon" && "$mon" != eDP-* ]] && has_ddc; then
    use_ddc=true
fi

cmd="${1:-get}"
arg="${2:-5}"

case "$cmd" in
    up)
        if $use_ddc; then
            ddc_step "+" "$arg"
        else
            brightnessctl set "${arg}%+" >/dev/null 2>&1 || true
        fi
        qs ipc call sounds feedback brightness brightnessTick >/dev/null 2>&1 || true
        ;;
    down)
        if $use_ddc; then
            ddc_step "-" "$arg"
        else
            brightnessctl set "${arg}%-" >/dev/null 2>&1 || true
        fi
        qs ipc call sounds feedback brightness brightnessTick >/dev/null 2>&1 || true
        ;;
    set)
        if $use_ddc; then
            ddc_set "$arg"
        else
            brightnessctl set "${arg}%" >/dev/null 2>&1 || true
        fi
        ;;
    get)
        if $use_ddc; then
            ddc_get || echo "100"
        else
            brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,"",$4); print $4}'
        fi
        ;;
    dim)
        if $use_ddc; then
            cur="$(ddc_get 2>/dev/null || true)"
            if [[ "$cur" =~ ^[0-9]+$ ]]; then
                printf '%s\n' "$cur" > "$DDC_SAVED"
                ddc_set "${arg:-15}"
            fi
        else
            brightnessctl -s set "${arg:-15}%" >/dev/null 2>&1 || true
        fi
        ;;
    restore)
        if $use_ddc && [[ -r "$DDC_SAVED" ]]; then
            saved="$(<"$DDC_SAVED")"
            rm -f "$DDC_SAVED"
            [[ "$saved" =~ ^[0-9]+$ ]] && ddc_set "$saved"
        else
            brightnessctl -r >/dev/null 2>&1 || true
        fi
        ;;
esac
