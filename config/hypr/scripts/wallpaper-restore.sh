#!/usr/bin/env bash
# Draw the wallpaper recorded by theme.py (set by the installer or the picker).
export PATH="$HOME/.local/bin:$HOME/.local/opt/hyprland-0.57.2/bin:$PATH"

# shellcheck source=/dev/null
source "$HOME/.config/hypr/scripts/power-lib.sh"

state="${XDG_STATE_HOME:-$HOME/.local/state}/lilzieus/state.json"
wp_cfg="$HOME/.config/quickshell/state/wallpaper.json"
picker_settings="$HOME/.config/quickshell/hyprquickpaper/settings.json"

img="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("wallpaper",""))' "$state" 2>/dev/null)"
[[ -f "$img" ]] || exit 0

resize="fill"
if [[ -r "$picker_settings" ]] && command -v jq >/dev/null 2>&1; then
    resize="$(jq -r '.resize // "fill"' "$picker_settings" 2>/dev/null || echo fill)"
fi
case "$resize" in
    fit)     awww_resize=fit;     mpv_scale="--panscan=0.0" ;;
    stretch) awww_resize=stretch; mpv_scale="--keepaspect=no" ;;
    center)  awww_resize=no;      mpv_scale="--video-unscaled=yes" ;;
    *)       awww_resize=crop;    mpv_scale="--panscan=1.0" ;;
esac

# Wait for the awww daemon to be ready (up to ~5s)
for _ in {1..20}; do
    awww query >/dev/null 2>&1 && break
    sleep 0.25
done

awww img "$img" --resize "$awww_resize" -t none

pause_on_bat="true"
if [[ -r "$wp_cfg" ]] && command -v jq >/dev/null 2>&1; then
    pause_on_bat="$(jq -r 'if has("pauseOnBattery") then (.pauseOnBattery | tostring) else "true" end' "$wp_cfg" 2>/dev/null || echo true)"
fi

last_live="$HOME/.cache/lilzieus/last-live"
if [[ -f "$last_live" ]] && { [[ "$pause_on_bat" != "true" ]] || is_on_ac; }; then
    vid="$(<"$last_live")"
    if [[ -f "$vid" ]]; then
        pkill -CONT -x mpvpaper 2>/dev/null || true
        pkill -x mpvpaper 2>/dev/null || true
        setsid -f mpvpaper -o "no-audio loop hwdec=vaapi gpu-hwdec-interop=vaapi display-fps-override=30 profile=fast scale=bilinear dscale=bilinear cscale=bilinear dither=no deband=no no-sub no-osc no-osd-bar no-terminal really-quiet msg-level=all=error $mpv_scale" '*' "$vid" \
            >/dev/null 2>"$HOME/.cache/lilzieus/mpvpaper.log"
        if [[ -x "$HOME/.config/hypr/scripts/live-wallpaper-pause.sh" ]]; then
            setsid -f bash -c 'sleep 0.35; "$HOME/.config/hypr/scripts/live-wallpaper-pause.sh" --once' >/dev/null 2>&1
        fi
    fi
fi
