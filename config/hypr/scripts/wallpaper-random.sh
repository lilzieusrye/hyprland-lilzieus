#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/opt/hyprland-0.57.2/bin:$HOME/.local/bin:$PATH"

# shellcheck source=/dev/null
source "$HOME/.config/hypr/scripts/power-lib.sh"

WP_CFG="$HOME/.config/quickshell/state/wallpaper.json"
PICKER_SETTINGS="$HOME/.config/quickshell/hyprquickpaper/settings.json"
PICKER_CONFIG="$HOME/.config/quickshell/hyprquickpaper/config.json"

wp_json_bool() {
    local file="$1" key="$2" def="$3"
    if [[ -r "$file" ]] && command -v jq >/dev/null 2>&1; then
        jq -r --arg k "$key" --argjson d "$def" 'if has($k) then (.[$k] | tostring) else ($d | tostring) end' "$file" 2>/dev/null || echo "$def"
    else
        echo "$def"
    fi
}

wp_json_str() {
    local file="$1" key="$2" def="$3"
    if [[ -r "$file" ]] && command -v jq >/dev/null 2>&1; then
        jq -r --arg k "$key" --arg d "$def" 'if (.[$k] // "") != "" then (.[$k] | tostring) else $d end' "$file" 2>/dev/null || echo "$def"
    else
        echo "$def"
    fi
}

cfg_dir="$(wp_json_str "$PICKER_CONFIG" wallpaper_path '$HOME/Pictures/Wallpapers')"
cfg_dir="${cfg_dir/\$HOME/$HOME}"
cfg_dir="${cfg_dir%/}"

WALL_DIR="${WALL_DIR:-$cfg_dir}"
TRANSITION="${WALL_TRANSITION:-$(wp_json_str "$PICKER_SETTINGS" transition fade)}"
DURATION="${WALL_DURATION:-$(wp_json_str "$PICKER_SETTINGS" transitionDuration 1)}"
RESIZE="${WALL_RESIZE:-$(wp_json_str "$PICKER_SETTINGS" resize fill)}"
INCLUDE_LIVE="$(wp_json_bool "$WP_CFG" includeLiveInRandom true)"
PAUSE_ON_BAT="$(wp_json_bool "$WP_CFG" pauseOnBattery true)"

[[ -d "$WALL_DIR" ]] || exit 0
awww query >/dev/null 2>&1 || exit 0

# Skip wallpaper transition while a visible workspace has a true fullscreen window (games/video).
# Note: Hyprland bitmask fullscreen=1 is maximized (bar visible), fullscreen>=2 is true fullscreen.
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    fs=$(jq -n \
        --argjson mons "$(hyprctl -j monitors 2>/dev/null || echo '[]')" \
        --argjson cls  "$(hyprctl -j clients 2>/dev/null || echo '[]')" \
        '[$mons[].activeWorkspace.id] as $act | any($cls[]; .mapped and (.hidden | not) and ((.fullscreen // 0) >= 2) and ([.workspace.id] | inside($act)))' \
        2>/dev/null || echo false)
    [[ "$fs" == true ]] && exit 0
fi

current=""
if [[ -f "$HOME/.cache/lilzieus/last-wallpaper" ]]; then
    current="$(<"$HOME/.cache/lilzieus/last-wallpaper")"
fi
if [[ -z "$current" ]]; then
    current="$(awww query 2>/dev/null | sed -n 's/.*currently displaying: image: //p' | head -n1 || true)"
fi

allow_live=1
if [[ "$INCLUDE_LIVE" != "true" ]]; then
    allow_live=0
elif [[ "$PAUSE_ON_BAT" == "true" ]] && is_on_battery; then
    allow_live=0
fi

if [[ "$allow_live" == "1" ]]; then
    mapfile -d '' imgs < <(
        find "$WALL_DIR" -maxdepth 1 -type f \( \
            -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o \
            -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.avif' -o \
            -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \
        \) -print0
    )
else
    # Static images only (either user disabled live rotation or laptop is discharging on battery)
    mapfile -d '' imgs < <(
        find "$WALL_DIR" -maxdepth 1 -type f \( \
            -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o \
            -iname '*.webp' -o -iname '*.bmp' -o -iname '*.avif' \
        \) -print0
    )
fi

(( ${#imgs[@]} > 0 )) || exit 0

candidates=()
for img in "${imgs[@]}"; do
    [[ "$img" == "$current" ]] && continue
    candidates+=("$img")
done
(( ${#candidates[@]} > 0 )) || candidates=("${imgs[@]}")

idx="$(shuf -i "0-$(( ${#candidates[@]} - 1 ))" -n 1)"
next="${candidates[$idx]}"

if [[ -x "$HOME/.config/quickshell/hyprquickpaper/commands.sh" ]]; then
    exec "$HOME/.config/quickshell/hyprquickpaper/commands.sh" "$next" "$TRANSITION" "$DURATION" sync "$RESIZE"
else
    mkdir -p "$HOME/.cache/lilzieus"
    printf '%s\n' "$next" > "$HOME/.cache/lilzieus/last-wallpaper"
    awww img "$next" --resize crop -t "$TRANSITION" --transition-duration "$DURATION"
    if [[ -f "$HOME/.config/lilzieus/bin/theme.py" ]]; then
        python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$next" \
            >> "$HOME/.cache/lilzieus/theme.log" 2>&1 || true
    fi
fi
