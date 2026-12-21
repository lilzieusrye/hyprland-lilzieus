#!/usr/bin/env bash
# Smart brightness helper:
# - On laptop panel (eDP-*): reads sysfs directly and sets via brightnessctl or
#   systemd-logind D-Bus SetBrightness (works without root or video group).
# - On external monitors (HDMI-*, DP-*): uses ddcutil (DDC/CI) with cached I2C
#   bus when supported, and falls back gracefully if monitor has no DDC/CI.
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
BL_SAVED="$CACHE_DIR/backlight-saved"
LOCK_FILE="/tmp/lilzieus-ddc.lock"
mkdir -p "$CACHE_DIR"

focused_monitor() {
    hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null | head -n1
}

# ── Laptop Backlight (sysfs + brightnessctl / systemd-logind) ────────────────
backlight_dev() {
    local d
    for d in /sys/class/backlight/*; do
        [[ -d "$d" ]] || continue
        basename "$d"
        return 0
    done
    return 1
}

backlight_get() {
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

backlight_set() {
    local target="$1" dev max raw
    target="${target%%%}"
    [[ "$target" =~ ^[0-9]+$ ]] || return 1
    (( target < 1 )) && target=1
    (( target > 100 )) && target=100

    dev="$(backlight_dev)" || return 1
    max="$(<"/sys/class/backlight/$dev/max_brightness")"
    [[ "$max" =~ ^[0-9]+$ && "$max" -gt 0 ]] || return 1
    raw=$(( (target * max + 50) / 100 ))
    (( raw < 1 )) && raw=1
    (( raw > max )) && raw=$max

    # 1. Direct write / brightnessctl if user has write access (video group)
    if [[ -w "/sys/class/backlight/$dev/brightness" ]]; then
        if command -v brightnessctl >/dev/null 2>&1; then
            brightnessctl -q -d "$dev" set "$raw" >/dev/null 2>&1 && return 0
        fi
        printf '%s\n' "$raw" > "/sys/class/backlight/$dev/brightness" 2>/dev/null && return 0
    fi

    # 2. systemd-logind D-Bus SetBrightness (works out-of-the-box without root/video group)
    if command -v busctl >/dev/null 2>&1; then
        busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
            org.freedesktop.login1.Session SetBrightness ssu backlight "$dev" "$raw" >/dev/null 2>&1 && return 0
    fi

    # 3. Fallback via gdbus
    if command -v gdbus >/dev/null 2>&1; then
        gdbus call --system \
            --dest org.freedesktop.login1 \
            --object-path /org/freedesktop/login1/session/auto \
            --method org.freedesktop.login1.Session.SetBrightness \
            "backlight" "$dev" "$raw" >/dev/null 2>&1 && return 0
    fi

    return 1
}

backlight_step() {
    local dir="$1" step="${2:-5}" cur next
    cur="$(backlight_get 2>/dev/null || echo 50)"
    if [[ "$dir" == "+" ]]; then
        next=$(( cur + step ))
    else
        next=$(( cur - step ))
    fi
    (( next < 1 )) && next=1
    (( next > 100 )) && next=100
    backlight_set "$next"
}

# ── External Monitor DDC/CI (ddcutil) ────────────────────────────────────────
has_i2c() {
    command -v ddcutil >/dev/null 2>&1 || return 1
    local dev
    for dev in /dev/i2c-*; do
        [[ -r "$dev" && -w "$dev" ]] && return 0
    done
    return 1
}

ddc_detect_bus() {
    local target_mon="${1:-default}"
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
        printf '%s\n' "$bus" > "$CACHE_DIR/ddc-bus-${target_mon}"
        printf '%s\n' "$bus"
        return 0
    fi
    # Cache negative result briefly so monitors without DDC/CI don't stall every call
    printf 'none\n' > "$CACHE_DIR/ddc-bus-${target_mon}"
    return 1
}

ddc_bus_for() {
    local target_mon="${1:-default}"
    local bus_file="$CACHE_DIR/ddc-bus-${target_mon}"
    local bus=""
    if [[ -r "$bus_file" ]]; then
        bus="$(<"$bus_file")"
        if [[ "$bus" == "none" ]]; then
            local mtime now
            mtime=$(stat -c %Y "$bus_file" 2>/dev/null || echo 0)
            now=$(date +%s)
            if (( now - mtime < 30 )); then
                return 1
            fi
        elif [[ "$bus" =~ ^[0-9]+$ && -r "/dev/i2c-$bus" && -w "/dev/i2c-$bus" ]]; then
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
    return 1
}

ddc_get() {
    local val
    # Fast path: use recent cache when queried rapidly by Bar/SidePanel
    if [[ -r "$DDC_CACHE" ]]; then
        local mtime now cached
        mtime=$(stat -c %Y "$DDC_CACHE" 2>/dev/null || echo 0)
        now=$(date +%s)
        cached="$(<"$DDC_CACHE")"
        if [[ "$cached" =~ ^[0-9]+$ ]] && (( now - mtime < 15 )); then
            printf '%s\n' "$cached"
            return 0
        fi
    fi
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
    target="${target%%%}"
    [[ "$target" =~ ^[0-9]+$ ]] || return 1
    (( target < 1 )) && target=1
    (( target > 100 )) && target=100
    (
        flock -w 2 9 || exit 0
        if ddc_exec "$mon" setvcp 10 "$target" >/dev/null; then
            printf '%s\n' "$target" > "$DDC_CACHE"
            qs ipc call mediaosd brightnessPct "$target" >/dev/null 2>&1 || true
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
            qs ipc call mediaosd brightnessPct "$next" >/dev/null 2>&1 || true
        fi
    ) 9>"$LOCK_FILE"
}

mon="$(focused_monitor)"
use_ddc=false
if [[ -n "$mon" && "$mon" != eDP-* ]] && has_i2c && ddc_bus_for "$mon" >/dev/null 2>&1; then
    use_ddc=true
fi

cmd="${1:-get}"
arg="${2:-5}"

case "$cmd" in
    up)
        if $use_ddc; then
            ddc_step "+" "$arg"
        else
            backlight_step "+" "$arg" || true
        fi
        qs ipc call sounds feedback brightness brightnessTick >/dev/null 2>&1 || true
        ;;
    down)
        if $use_ddc; then
            ddc_step "-" "$arg"
        else
            backlight_step "-" "$arg" || true
        fi
        qs ipc call sounds feedback brightness brightnessTick >/dev/null 2>&1 || true
        ;;
    set)
        if $use_ddc; then
            ddc_set "$arg"
        else
            backlight_set "$arg" || true
        fi
        ;;
    get)
        if $use_ddc; then
            ddc_get || echo "100"
        else
            backlight_get || echo "100"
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
            cur="$(backlight_get 2>/dev/null || true)"
            if [[ "$cur" =~ ^[0-9]+$ ]]; then
                printf '%s\n' "$cur" > "$BL_SAVED"
                backlight_set "${arg:-15}" || true
            fi
        fi
        ;;
    restore)
        if $use_ddc && [[ -r "$DDC_SAVED" ]]; then
            saved="$(<"$DDC_SAVED")"
            rm -f "$DDC_SAVED"
            [[ "$saved" =~ ^[0-9]+$ ]] && ddc_set "$saved"
        elif [[ -r "$BL_SAVED" ]]; then
            saved="$(<"$BL_SAVED")"
            rm -f "$BL_SAVED"
            [[ "$saved" =~ ^[0-9]+$ ]] && backlight_set "$saved" || true
        fi
        ;;
esac
