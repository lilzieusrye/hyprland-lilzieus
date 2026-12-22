#!/usr/bin/env bash
# Draw the wallpaper recorded by theme.py (set by the installer or the picker).
export PATH="$HOME/.local/bin:$HOME/.local/opt/hyprland-0.57.2/bin:$PATH"
state="${XDG_STATE_HOME:-$HOME/.local/state}/lilzieus/state.json"

img="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("wallpaper",""))' "$state" 2>/dev/null)"
[[ -f "$img" ]] || exit 0

# Wait for the awww daemon to be ready (up to ~5s)
for _ in {1..20}; do
    awww query >/dev/null 2>&1 && break
    sleep 0.25
done

awww img "$img" -t none

last_live="$HOME/.cache/lilzieus/last-live"
on_ac=1
if [[ -r /sys/class/power_supply/AC/online ]]; then
    on_ac="$(</sys/class/power_supply/AC/online)"
fi
if [[ "$on_ac" == "1" && -f "$last_live" ]]; then
    vid="$(<"$last_live")"
    if [[ -f "$vid" ]]; then
        pkill -CONT -x mpvpaper 2>/dev/null || true
        pkill -x mpvpaper 2>/dev/null || true
        setsid -f mpvpaper -o "no-audio loop hwdec=vaapi gpu-hwdec-interop=vaapi display-fps-override=30 profile=fast scale=bilinear dscale=bilinear cscale=bilinear dither=no deband=no no-sub no-osc no-osd-bar no-terminal really-quiet msg-level=all=error --panscan=1.0" '*' "$vid" \
            >/dev/null 2>"$HOME/.cache/lilzieus/mpvpaper.log"
        if [[ -x "$HOME/.config/hypr/scripts/live-wallpaper-pause.sh" ]]; then
            setsid -f bash -c 'sleep 0.35; "$HOME/.config/hypr/scripts/live-wallpaper-pause.sh" --once' >/dev/null 2>&1
        fi
    fi
fi
