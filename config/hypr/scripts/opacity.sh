#!/bin/bash
# ~/.config/hypr/scripts/opacity.sh
#   opacity.sh            open the Quickshell opacity switcher (rofi menu as fallback)
#   opacity.sh get        print the current window opacity in percent (20-100)
#   opacity.sh set <pct>  apply a window opacity in percent (20-100)

RULES="$HOME/.config/hypr/rules.lua"
ROFI_COLORS="$HOME/.config/rofi/colors.rasi"

get_pct() {
    local v
    v=$(grep -m1 -oE 'opacity = "[0-9.]+ override"' "$RULES" 2>/dev/null | grep -oE '[0-9.]+')
    [ -n "$v" ] || v=1.0
    awk -v v="$v" 'BEGIN { p = int(v * 100 + 0.5); if (p < 20) p = 20; if (p > 100) p = 100; print p }'
}

set_pct() {
    local pct="$1"
    [[ "$pct" =~ ^[0-9]+$ ]] || exit 1
    (( pct < 20 )) && pct=20
    (( pct > 100 )) && pct=100

    local opacity alpha
    opacity=$(awk -v p="$pct" 'BEGIN { if (p >= 100) print "1.0"; else printf "%.2f", p / 100 }')
    alpha=$(awk -v p="$pct" 'BEGIN { printf "%02X", int(p * 255 / 100 + 0.5) }')

    sed -i --follow-symlinks "0,/opacity = \".* override\"/s//opacity = \"$opacity override\"/" "$RULES"
    sed -i -E "s/(bg:[[:space:]]*#[0-9A-Fa-f]{6})([0-9A-Fa-f]{2})?;/\1$alpha;/" "$ROFI_COLORS"

    hyprctl reload > /dev/null 2>&1

    # "SYNC OPACITY SCRIPT" is OFF (Missing file/key means ON.)
    if grep -qE '"qsOpacityFollow"[[:space:]]*:[[:space:]]*false' \
        "$HOME/.config/quickshell/state/performance.json" 2>/dev/null; then
        exit 0
    fi
    # Quickshell: change the running instance live (Theme saves the value to hub.json itself).
    if ! qs ipc call theme setBgAlpha "$opacity" > /dev/null 2>&1; then
        local state="$HOME/.config/quickshell/state/hub.json"
        mkdir -p "$(dirname "$state")"
        if command -v jq > /dev/null 2>&1; then
            local tmp
            tmp=$(mktemp)
            if [ -s "$state" ]; then
                jq --argjson a "$opacity" '.bgAlpha = $a' "$state" > "$tmp"
            else
                jq -n --argjson a "$opacity" '{bgAlpha: $a}' > "$tmp"
            fi && mv "$tmp" "$state" || rm -f "$tmp"
        else
            printf '{"bgAlpha": %s}\n' "$opacity" > "$state"
        fi
        setsid qs > /dev/null 2>&1 &
    fi
}

case "${1:-}" in
    get) get_pct ;;
    set) set_pct "${2:-100}" ;;
    *)
        if qs ipc call opacity toggle > /dev/null 2>&1; then
            exit 0
        fi
        choice=$(printf "100%%\n90%%\n80%%\n70%%\n60%%\n50%%\n40%%\n30%%\n20%%" | rofi -dmenu -p "Opacity")
        [ -n "$choice" ] && set_pct "${choice%\%}"
        ;;
esac
