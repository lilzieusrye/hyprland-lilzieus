#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/opt/hyprland-0.57.2/bin:$HOME/.local/bin:$PATH"

WALL_DIR="${WALL_DIR:-$HOME/Pictures/Wallpapers}"
TRANSITION="${WALL_TRANSITION:-fade}"
DURATION="${WALL_DURATION:-1}"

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

on_ac=1
if [[ -r /sys/class/power_supply/AC/online ]]; then
    on_ac="$(</sys/class/power_supply/AC/online)"
fi

if [[ "$on_ac" == "1" ]]; then
    mapfile -d '' imgs < <(
        find "$WALL_DIR" -maxdepth 1 -type f \( \
            -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o \
            -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.avif' -o \
            -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' \
        \) -print0
    )
else
    # On battery: only randomize static images to save power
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
    exec "$HOME/.config/quickshell/hyprquickpaper/commands.sh" "$next" "$TRANSITION" "$DURATION" sync
else
    mkdir -p "$HOME/.cache/lilzieus"
    printf '%s\n' "$next" > "$HOME/.cache/lilzieus/last-wallpaper"
    awww img "$next" --resize crop -t "$TRANSITION" --transition-duration "$DURATION"
    if [[ -f "$HOME/.config/lilzieus/bin/theme.py" ]]; then
        python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$next" \
            >> "$HOME/.cache/lilzieus/theme.log" 2>&1 || true
    fi
fi
