#!/usr/bin/env bash
# Simple laptop backlight helper (internal panel only, ignores external monitors).
# Usage:
#   brightness.sh up [step]
#   brightness.sh down [step]
#   brightness.sh set <pct>
#   brightness.sh get
#   brightness.sh dim [pct]
#   brightness.sh restore

set -u

SAVED_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/lilzieus/backlight-saved"

backlight_dev() {
    local d
    for d in /sys/class/backlight/*; do
        [[ -d "$d" ]] || continue
        basename "$d"
        return 0
    done
    return 1
}

get_pct() {
    local dev cur max pct
    dev="$(backlight_dev)" || return 1
    cur="$(<"/sys/class/backlight/$dev/brightness")"
    max="$(<"/sys/class/backlight/$dev/max_brightness")"
    [[ "$cur" =~ ^[0-9]+$ && "$max" =~ ^[0-9]+$ && "$max" -gt 0 ]] || return 1
    pct=$(( (cur * 100 + max / 2) / max ))
    (( pct < 1 )) && pct=1
    (( pct > 100 )) && pct=100
    printf '%s\n' "$pct"
}

set_pct() {
    local target="${1%%%}" dev max raw
    [[ "$target" =~ ^[0-9]+$ ]] || return 1
    (( target < 1 )) && target=1
    (( target > 100 )) && target=100

    dev="$(backlight_dev)" || return 1
    max="$(<"/sys/class/backlight/$dev/max_brightness")"
    [[ "$max" =~ ^[0-9]+$ && "$max" -gt 0 ]] || return 1
    raw=$(( (target * max + 50) / 100 ))
    (( raw < 1 )) && raw=1
    (( raw > max )) && raw=$max

    if [[ -w "/sys/class/backlight/$dev/brightness" ]]; then
        printf '%s\n' "$raw" > "/sys/class/backlight/$dev/brightness" 2>/dev/null && return 0
    fi

    if command -v busctl >/dev/null 2>&1; then
        busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
            org.freedesktop.login1.Session SetBrightness ssu backlight "$dev" "$raw" >/dev/null 2>&1 && return 0
    fi

    if command -v gdbus >/dev/null 2>&1; then
        gdbus call --system \
            --dest org.freedesktop.login1 \
            --object-path /org/freedesktop/login1/session/auto \
            --method org.freedesktop.login1.Session.SetBrightness \
            "backlight" "$dev" "$raw" >/dev/null 2>&1 && return 0
    fi

    return 1
}

step_pct() {
    local dir="$1" step="${2:-5}" cur next
    cur="$(get_pct 2>/dev/null || echo 50)"
    if [[ "$dir" == "+" ]]; then
        next=$(( cur + step ))
    else
        next=$(( cur - step ))
    fi
    (( next < 1 )) && next=1
    (( next > 100 )) && next=100
    set_pct "$next"
}

cmd="${1:-get}"
arg="${2:-5}"

SOUNDS_FILE="$HOME/.config/quickshell/state/sounds.json"

play_tick() {
    [[ -r "$SOUNDS_FILE" ]] || return 0
    local json
    json="$(<"$SOUNDS_FILE")"
    if [[ "$json" == *'"enabled": true'* && "$json" == *'"brightnessTick": true'* ]]; then
        qs ipc call sounds feedback brightness brightnessTick >/dev/null 2>&1 &
    fi
}

case "$cmd" in
    up)
        step_pct "+" "$arg" || true
        play_tick
        ;;
    down)
        step_pct "-" "$arg" || true
        play_tick
        ;;
    set)
        set_pct "$arg" || true
        ;;
    get)
        get_pct || echo "100"
        ;;
    dim)
        target="${arg:-15}"
        cur="$(get_pct 2>/dev/null || true)"
        if [[ "$cur" =~ ^[0-9]+$ && "$target" =~ ^[0-9]+$ ]] && (( cur > target )); then
            mkdir -p "$(dirname "$SAVED_FILE")"
            printf '%s\n' "$cur" > "$SAVED_FILE"
            set_pct "$target" || true
        fi
        ;;
    restore)
        if [[ -r "$SAVED_FILE" ]]; then
            saved="$(<"$SAVED_FILE")"
            rm -f "$SAVED_FILE"
            [[ "$saved" =~ ^[0-9]+$ ]] && set_pct "$saved" || true
        fi
        ;;
esac
