#!/usr/bin/env bash
export PATH="$HOME/.local/bin:$HOME/.local/opt/hyprland-0.57.2/bin:$PATH"
# Usage: commands.sh <wallpaper-file> [transition] [duration-seconds]
# transition: fade, wipe, grow, outer, wave, center, any, random (default: outer)
# Both optional arguments are passed in by the wallpaper picker's settings menu.

img="$1"
transition="${2:-outer}"
duration="${3:-1}"
resize="${5:-fill}"

case "$transition" in
    none|simple|fade|left|right|top|bottom|wipe|wave|grow|center|any|outer|random) ;;
    *) transition=outer ;;
esac
[[ "$duration" =~ ^[0-9]+([.][0-9]+)?$ ]] || duration=1

# picker label -> awww --resize value (and mpv scaling for live wallpapers)
case "$resize" in
    fit)     awww_resize=fit;     mpv_scale="--panscan=0.0" ;;
    stretch) awww_resize=stretch; mpv_scale="--keepaspect=no" ;;
    center)  awww_resize=no;      mpv_scale="--video-unscaled=yes" ;;
    *)       awww_resize=crop;    mpv_scale="--panscan=1.0" ;;
esac

[[ -f "$img" ]] || { echo "commands.sh: not a file: $img" >&2; exit 1; }
mkdir -p "$HOME/.cache/lilzieus"
echo "$img" > "$HOME/.cache/lilzieus/last-wallpaper"

mkdir -p "$HOME/.cache/lilzieus"
frames="$HOME/.cache/lilzieus/gif-frames"
theme_img="$img"

case "${img,,}" in
    *.mp4|*.mkv|*.webm|*.mov)
        # grab the first frame (used for the awww transition and for theme.py)
        mkdir -p "$frames"
        theme_img="$frames/$(basename "${img%.*}").png"
        if [[ ! -f "$theme_img" ]]; then
            ffmpeg -nostdin -loglevel error -y -i "$img" -frames:v 1 "$theme_img" \
                2>>"$HOME/.cache/lilzieus/theme.log" || theme_img=""
        fi

        # mpvpaper can't do transitions, so stop the old one, let awww animate
        # to the video's first frame, then start mpvpaper on top once it's done
        pkill -CONT -x mpvpaper; pkill -x mpvpaper
        if [[ -n "$theme_img" ]]; then
            awww img "$theme_img" --resize "$awww_resize" -t "$transition" --transition-duration "$duration"
            sleep "$duration"
        fi
        setsid -f mpvpaper -o "no-audio loop hwdec=vaapi gpu-hwdec-interop=vaapi display-fps-override=30 profile=fast scale=bilinear dscale=bilinear cscale=bilinear dither=no deband=no no-sub no-osc no-osd-bar no-terminal really-quiet msg-level=all=error $mpv_scale" '*' "$img" \
            >/dev/null 2>"$HOME/.cache/lilzieus/mpvpaper.log"
        echo "$img" > "$HOME/.cache/lilzieus/last-live"
        if [[ -x "$HOME/.config/hypr/scripts/live-wallpaper-pause.sh" ]]; then
            setsid -f bash -c 'sleep 0.35; "$HOME/.config/hypr/scripts/live-wallpaper-pause.sh" --once' >/dev/null 2>&1
        fi
        ;;
    *)
        # static/GIF wallpaper: stop any live wallpaper so it doesn't cover awww
        pkill -CONT -x mpvpaper; pkill -x mpvpaper
        rm -f "$HOME/.cache/lilzieus/last-live"

        # awww handles GIFs natively and keeps them animated
        awww img "$img" --resize "$awww_resize" -t "$transition" --transition-duration "$duration"

        # theme.py wants a still image, so use the first frame for animated formats
        case "${img,,}" in
            *.gif)
                mkdir -p "$frames"
                theme_img="$frames/$(basename "${img%.*}").png"
                if [[ ! -f "$theme_img" ]]; then
                    convert "${img}[0]" "$theme_img" 2>>"$HOME/.cache/lilzieus/theme.log" \
                        || theme_img="$img"   # fall back to the original on failure
                fi
                ;;
        esac
        ;;
esac

[[ -n "$theme_img" && -f "$theme_img" ]] || exit 0
ln -sf "$theme_img" "$HOME/.cache/lilzieus/current-still.png"
[[ "$4" == "notheme" ]] && exit 0
# run theme.py, then make open GTK apps (Thunar etc.) reload the new colors
if [[ "$4" == "sync" ]]; then
    # used by the 5-minute timer: stay in the foreground so a oneshot service waits for it
    python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$theme_img" \
        >>"$HOME/.cache/lilzieus/theme.log" 2>&1
else
    setsid -f bash -c '
        python3 "$HOME/.config/lilzieus/bin/theme.py" wallpaper "$1"
    ' _ "$theme_img" >>"$HOME/.cache/lilzieus/theme.log" 2>&1
fi