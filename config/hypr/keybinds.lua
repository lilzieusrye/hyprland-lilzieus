-- ~/.config/hypr/keybinds.lua
-- Docs: https://wiki.hypr.land/Configuring/Basics/Binds/
--       https://wiki.hypr.land/Configuring/Basics/Dispatchers/

-- Defaults. Overrides come from state/binds.lua as kb_* (never reuse
-- terminal/browser — those globals are the program names from hyprland.lua).
local terminal_key      = "T"
local launcher_key      = "D"
local sidepanel_key     = "S"
local files_key         = "E"
local browser_key       = "B"
local close_key         = "Q"
local lock_key          = "Tab"
local power_key         = "GRAVE"
local settings_key      = "I"
local wallpapers_key    = "W"
local colorpicker_key   = "SHIFT + C"
local fullscreen_key    = "F"
local opacity_key       = "O"
local theme_key         = "period"
local todo_key          = "C"
local bar_key           = "SHIFT + W"
local clipboard_key     = "V"
local layout_key        = "X"
local float_key         = "Space"
local shot_key          = "Delete"
local shot_area_key     = "SHIFT + Delete"
local mic_key           = "M"
local overview_key      = "G"
local scratch_kitty_key = "Z"
local scratch_editor_key = "E"
local display_key       = "P"
local wallpaper_random_key = "ALT + W"
local im_toggle_key     = "CTRL + Space"
local game_passthrough_key = "F12"

do
    local f = os.getenv("HOME") .. "/.config/quickshell/state/binds.lua"
    local fh = io.open(f, "r")
    if fh then
        fh:close()
        local ok, err = pcall(dofile, f)
        if not ok then
            print("state/binds.lua failed: " .. tostring(err))
        else
            if kb_terminal      then terminal_key      = kb_terminal end
            if kb_launcher      then launcher_key      = kb_launcher end
            if kb_sidepanel     then sidepanel_key     = kb_sidepanel end
            if kb_files         then files_key         = kb_files end
            if kb_browser       then browser_key       = kb_browser end
            if kb_close         then close_key         = kb_close end
            if kb_lock          then lock_key          = kb_lock end
            if kb_power         then power_key         = kb_power end
            if kb_settings      then settings_key      = kb_settings end
            if kb_wallpapers    then wallpapers_key    = kb_wallpapers end
            if kb_colorpicker   then colorpicker_key   = kb_colorpicker end
            if kb_fullscreen    then fullscreen_key    = kb_fullscreen end
            if kb_opacity       then opacity_key       = kb_opacity end
            if kb_theme         then theme_key         = kb_theme end
            if kb_todo          then todo_key          = kb_todo end
            if kb_bar           then bar_key           = kb_bar end
            if kb_clipboard     then clipboard_key     = kb_clipboard end
            if kb_layout        then layout_key        = kb_layout end
            if kb_float         then float_key         = kb_float end
            if kb_shot          then shot_key          = kb_shot end
            if kb_shot_area     then shot_area_key     = kb_shot_area end
            if kb_mic           then mic_key           = kb_mic end
            if kb_overview      then overview_key      = kb_overview end
            if kb_scratch_kitty then scratch_kitty_key = kb_scratch_kitty end
            if kb_scratch_editor then scratch_editor_key = kb_scratch_editor end
            if kb_display       then display_key       = kb_display end
            if kb_wallpaper_random then wallpaper_random_key = kb_wallpaper_random end
            if kb_im_toggle     then im_toggle_key     = kb_im_toggle end
            if kb_game_passthrough then game_passthrough_key = kb_game_passthrough end
        end
    end
end

-- Symbols are not valid Hyprland key names, so map them to their xkb keysym
-- names. The settings GUI can emit them (e.g. "." for the theme bind), and an
-- unparsable key string otherwise aborts the rest of this file.
local keysym_names = {
    ["."] = "period",
    [","] = "comma",
    ["/"] = "slash",
    ["-"] = "minus",
    ["="] = "equal",
    [";"] = "semicolon",
    ["'"] = "apostrophe",
    ["`"] = "GRAVE",
    ["["] = "bracketleft",
    ["]"] = "bracketright",
    ["\\"] = "backslash",
}

local function normalize_key(value)
    local text = tostring(value or "")
    local whole = text:match("^%s*(.-)%s*$")
    if keysym_names[whole] then
        return keysym_names[whole]
    end

    local parts = {}
    for token in text:gmatch("[^+]+") do
        local trimmed = token:match("^%s*(.-)%s*$")
        if trimmed ~= "" then
            parts[#parts + 1] = keysym_names[trimmed] or trimmed
        end
    end
    if #parts == 0 then
        return whole
    end
    return table.concat(parts, " + ")
end

terminal_key      = normalize_key(terminal_key)
launcher_key      = normalize_key(launcher_key)
sidepanel_key     = normalize_key(sidepanel_key)
files_key         = normalize_key(files_key)
browser_key       = normalize_key(browser_key)
close_key         = normalize_key(close_key)
lock_key          = normalize_key(lock_key)
power_key         = normalize_key(power_key)
settings_key      = normalize_key(settings_key)
wallpapers_key    = normalize_key(wallpapers_key)
colorpicker_key   = normalize_key(colorpicker_key)
fullscreen_key    = normalize_key(fullscreen_key)
opacity_key       = normalize_key(opacity_key)
theme_key         = normalize_key(theme_key)
todo_key          = normalize_key(todo_key)
bar_key           = normalize_key(bar_key)
clipboard_key     = normalize_key(clipboard_key)
layout_key        = normalize_key(layout_key)
float_key         = normalize_key(float_key)
shot_key          = normalize_key(shot_key)
shot_area_key     = normalize_key(shot_area_key)
mic_key           = normalize_key(mic_key)
overview_key      = normalize_key(overview_key)
scratch_kitty_key = normalize_key(scratch_kitty_key)
scratch_editor_key = normalize_key(scratch_editor_key)
display_key       = normalize_key(display_key)
wallpaper_random_key = normalize_key(wallpaper_random_key)
im_toggle_key     = normalize_key(im_toggle_key)
game_passthrough_key = normalize_key(game_passthrough_key)

-- A single bad key string must not take the rest of the config down with it.
local function bind(keys, ...)
    local ok, err = pcall(hl.bind, keys, ...)
    if not ok then
        print("keybinds.lua: skipped bind '" .. tostring(keys) .. "': " .. tostring(err))
    end
end

local home = os.getenv("HOME")

-- Reusable floating scratchpad drawer toggle (slides down from top on show, up into top on hide)
local scratch_pending = {}
local scratch_hiding = {}
local scratch_gen = {}
local scratch_timers = {}

local function cancel_scratch_timer(key)
    local t = scratch_timers[key]
    if t ~= nil then
        pcall(function() t:set_enabled(false) end)
        scratch_timers[key] = nil
    end
end

local function make_scratchpad_toggle(win_class, special_name, launch_cmd, side)
    return function()
        local target = nil
        for _, w in ipairs(hl.get_windows()) do
            if w.class == win_class then
                target = w
                break
            end
        end

        local mon = hl.get_active_monitor()
        local mx = (mon and mon.x) or 0
        local my = (mon and mon.y) or 0
        local mw = (mon and mon.width) or 1920
        local mh = (mon and mon.height) or 1080
        local tw = math.floor(mw * 0.288)
        local th = math.floor(mh * 0.658)
        local tx = (side == "left") and (mx + 26) or (mx + mw - tw - 26)
        local ty = my + math.floor(mh * 0.068)
        local off_y = my - th - 36

        -- cursor goes to the middle of the drawer once it is summoned
        local function center_cursor()
            local ok, err = pcall(function()
                hl.dispatch(hl.dsp.cursor.move({
                    x = tx + math.floor(tw / 2),
                    y = ty + math.floor(th / 2),
                }))
            end)
            if not ok then print("keybinds.lua: cursor move failed: " .. tostring(err)) end
        end

        if target == nil then
            local now = os.time()
            if scratch_pending[win_class] and (now - scratch_pending[win_class]) < 3 then
                return
            end
            scratch_pending[win_class] = now
            hl.dispatch(hl.dsp.exec_cmd(launch_cmd))
            hl.timer(center_cursor, { timeout = 350, type = "oneshot" })
            return
        end

        scratch_pending[win_class] = nil
        local active_ws = hl.get_active_workspace()
        local addr = "address:" .. target.address
        local on_current_ws = active_ws ~= nil and target.workspace ~= nil and target.workspace.id == active_ws.id
        local was_hiding = scratch_hiding[win_class] == true

        local gen = (scratch_gen[win_class] or 0) + 1
        scratch_gen[win_class] = gen
        cancel_scratch_timer(win_class)

        if on_current_ws and not was_hiding then
            -- Slide straight up out of the top edge, then silently tuck into its special drawer
            scratch_hiding[win_class] = true
            hl.dispatch(hl.dsp.window.move({ x = tx, y = off_y, relative = false, window = addr }))
            scratch_timers[win_class] = hl.timer(function()
                if scratch_gen[win_class] ~= gen then return end
                scratch_hiding[win_class] = false
                scratch_timers[win_class] = nil
                hl.dispatch(hl.dsp.window.move({
                    workspace = "special:" .. special_name,
                    follow = false,
                    window = addr,
                }))
            end, { timeout = 230, type = "oneshot" })
        else
            -- Summon: reverse mid-flight if hiding, or enter above top edge and glide down smoothly
            scratch_hiding[win_class] = false
            if was_hiding and on_current_ws then
                hl.dispatch(hl.dsp.focus({ window = addr }))
                hl.dispatch(hl.dsp.window.resize({ x = tw, y = th, relative = false, window = addr }))
                hl.dispatch(hl.dsp.window.move({ x = tx, y = ty, relative = false, window = addr }))
                center_cursor()
            else
                -- Stage off-top while still hidden, then move onto active workspace and glide down
                hl.dispatch(hl.dsp.window.resize({ x = tw, y = th, relative = false, window = addr }))
                hl.dispatch(hl.dsp.window.move({ x = tx, y = off_y, relative = false, window = addr }))
                if active_ws ~= nil then
                    hl.dispatch(hl.dsp.window.move({
                        workspace = active_ws.id,
                        follow = false,
                        window = addr,
                    }))
                end
                hl.dispatch(hl.dsp.focus({ window = addr }))
                scratch_timers[win_class] = hl.timer(function()
                    if scratch_gen[win_class] ~= gen then return end
                    scratch_timers[win_class] = nil
                    hl.dispatch(hl.dsp.window.move({ x = tx, y = ty, relative = false, window = addr }))
                    center_cursor()
                end, { timeout = 16, type = "oneshot" })
            end
        end
    end
end

local toggle_scratch_kitty = make_scratchpad_toggle(
    "kitty-scratch",
    "scratch",
    "kitty --class kitty-scratch",
    "right"
)

local toggle_scratch_editor = make_scratchpad_toggle(
    "org.gnome.TextEditor",
    "editor",
    "gnome-text-editor",
    "left"
)

bind(mainMod .. " + " .. terminal_key,      hl.dsp.exec_cmd(terminal))
bind(mainMod .. " + " .. scratch_kitty_key, toggle_scratch_kitty)
bind(mainMod .. " + " .. scratch_editor_key, toggle_scratch_editor)
bind(mainMod .. " + " .. display_key,       hl.dsp.exec_cmd("qs ipc call display toggle"))
bind(mainMod .. " + " .. wallpaper_random_key, hl.dsp.exec_cmd(home .. "/.config/hypr/scripts/wallpaper-random.sh"))
bind(mainMod .. " + " .. launcher_key,      hl.dsp.exec_cmd("qs ipc call launcher toggle"))
bind(mainMod .. " + " .. overview_key,      hl.dsp.exec_cmd("qs ipc call overview toggle"))
bind(mainMod .. " + " .. sidepanel_key,         hl.dsp.exec_cmd("qs ipc call sidepanel toggle"))
bind(mainMod .. " + " .. files_key,         hl.dsp.exec_cmd(fileManager))
bind(mainMod .. " + " .. browser_key,       hl.dsp.exec_cmd("python3 " .. home .. "/.config/hypr/scripts/default-browser.py"))
bind(mainMod .. " + " .. close_key,         hl.dsp.window.close())
bind(mainMod .. " + " .. lock_key,          hl.dsp.exec_cmd("qs ipc call lock lock"))
bind(mainMod .. " + " .. power_key,         hl.dsp.exec_cmd("qs ipc call powermenu toggle"))
bind(mainMod .. " + " .. settings_key,      hl.dsp.exec_cmd("qs ipc call settings toggle"))
bind(mainMod .. " + " .. wallpapers_key,    hl.dsp.exec_cmd("qs -n -p ~/.config/quickshell/hyprquickpaper"))
bind(mainMod .. " + " .. colorpicker_key, hl.dsp.exec_cmd("qs ipc call colorpicker toggle"))
bind(mainMod .. " + " .. fullscreen_key,    hl.dsp.window.fullscreen({ mode = 0 }))
bind(mainMod .. " + " .. opacity_key,       hl.dsp.exec_cmd(home .. "/.config/hypr/scripts/opacity.sh"))
bind(mainMod .. " + " .. theme_key,         hl.dsp.exec_cmd("python3 " .. home .. "/.config/lilzieus/bin/theme.py toggle"))
bind(mainMod .. " + " .. todo_key,          hl.dsp.exec_cmd("qs ipc call todo toggle"))

bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

bind(mainMod .. " + " .. bar_key, hl.dsp.exec_cmd("qs ipc call bar toggle"))
bind(mainMod .. " + " .. clipboard_key, hl.dsp.exec_cmd("qs ipc call launcher clipboard"))

bind(shot_key, hl.dsp.exec_cmd([==[sh -c '
conf="$HOME/.config/quickshell/state/screenshot.conf"
[ -r "$conf" ] && . "$conf"
stamp="$(date +%F_%H-%M-%S).png"
if [ "${shot_full_save:-1}" = 1 ]; then
    dir="$HOME/Pictures/Screenshots"
    mkdir -p "$dir"
    file="$dir/$stamp"
else
    file="/tmp/shot-$stamp"
fi
grim "$file" || exit 1
if [ "${shot_full_clip:-1}" = 1 ]; then wl-copy --type image/png < "$file"; fi
qs ipc call screenshot notify "$file"
']==]))
bind(shot_area_key, hl.dsp.exec_cmd("qs ipc call lucidshot toggle"))
bind("Print", hl.dsp.exec_cmd("qs ipc call lucidshot toggle"))

-- Custom binds created in Settings > Keybinds (state/custom_binds.lua).
-- Keys are stored as full chords (SUPER only if it was held), so mainMod is not prepended.
do
    local f = home .. "/.config/quickshell/state/custom_binds.lua"
    local fh = io.open(f, "r")
    if fh then
        fh:close()
        local ok, custom = pcall(dofile, f)
        if not ok then
            print("state/custom_binds.lua failed: " .. tostring(custom))
        elseif type(custom) == "table" then
            for _, b in ipairs(custom) do
                if b.key and b.cmd then
                    if tostring(b.cmd):match("^%s*gnome%-text%-editor%s*$") then
                        bind(normalize_key(b.key), toggle_scratch_editor)
                    else
                        bind(normalize_key(b.key), hl.dsp.exec_cmd(b.cmd))
                    end
                end
            end
        end
    end
end

bind(im_toggle_key, hl.dsp.exec_cmd("fcitx5-remote -t"))

bind(mainMod .. " + " .. layout_key, hl.dsp.exec_cmd([==[sh -c '
layouts="$(hyprctl getoption input:kb_layout -j 2>/dev/null | jq -r .str 2>/dev/null)"
if [ "$(printf "%s\n" "$layouts" | tr "," "\n" | grep -c .)" -gt 1 ]; then
    hyprctl switchxkblayout current next
elif command -v fcitx5-remote >/dev/null 2>&1; then
    fcitx5-remote -t
fi
']==]))

bind(mainMod .. " + " .. float_key, function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    local w = hl.get_active_window()
    if w ~= nil and w.floating then
        local mon = hl.get_active_monitor()
        if mon ~= nil then
            local target_w = math.floor(mon.width * 0.85)
            local target_h = math.floor(mon.height * 0.85)
            hl.dispatch(hl.dsp.window.resize({ x = target_w, y = target_h, relative = false }))
            local mon_x = mon.x or 0
            local mon_y = mon.y or 0
            local target_x = mon_x + math.floor((mon.width - target_w) / 2)
            local target_y = mon_y + math.max(36, math.floor((mon.height - target_h) / 2) - 10)
            hl.dispatch(hl.dsp.window.move({ x = target_x, y = target_y, relative = false }))
        end
    end
end)

local function zoomfunction(value)
    local zoomvalue = hl.get_config("cursor:zoom_factor")
    if (zoomvalue + value) > 1.5 then
        hl.config({ cursor = { zoom_factor = 1.5 } })
    elseif (zoomvalue + value) < 1.0 then
        hl.config({ cursor = { zoom_factor = 1.0 } })
    else
        hl.config({ cursor = { zoom_factor = zoomvalue + value } })
    end
end
bind(mainMod .. " + mouse_down", function() zoomfunction(-0.5) end, { repeating = true })
bind(mainMod .. " + mouse_up", function() zoomfunction(0.5) end, { repeating = true })
bind(mainMod .. " + code:82", function() zoomfunction(-0.3) end, { repeating = true })
bind(mainMod .. " + code:86", function() zoomfunction(0.3) end, { repeating = true })

bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("sh -c 'brightnessctl set 5%+ && qs ipc call sounds feedback brightness brightnessTick'"), { locked = true, repeating = true })
bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("sh -c 'brightnessctl set 5%- && qs ipc call sounds feedback brightness brightnessTick'"), { locked = true, repeating = true })

for i = 1, 10 do
    local key = i % 10
    bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

bind("ALT + Tab", hl.dsp.focus({ workspace = "previous" }))

bind(mainMod .. " + SHIFT + E", hl.dsp.exit())

bind("ALT + A", hl.dsp.focus({ direction = "left" }))
bind("ALT + S", hl.dsp.focus({ direction = "down" }))
bind("ALT + W", hl.dsp.focus({ direction = "up" }))
bind("ALT + D", hl.dsp.focus({ direction = "right" }))

local function move_tiled(dir)
    return function()
        local w = hl.get_active_window()
        if w == nil or w.floating then return end
        hl.dispatch(hl.dsp.window.move({ direction = dir }))
    end
end

bind("ALT + SHIFT + A", move_tiled("left"))
bind("ALT + SHIFT + S", move_tiled("down"))
bind("ALT + SHIFT + W", move_tiled("up"))
bind("ALT + SHIFT + D", move_tiled("right"))

bind(mainMod .. " + CTRL + H", hl.dsp.window.resize({ x = -40, y = 0, relative = true }), { repeating = true })
bind(mainMod .. " + CTRL + L", hl.dsp.window.resize({ x = 40, y = 0, relative = true }), { repeating = true })
bind(mainMod .. " + CTRL + K", hl.dsp.window.resize({ x = 0, y = -40, relative = true }), { repeating = true })
bind(mainMod .. " + CTRL + J", hl.dsp.window.resize({ x = 0, y = 40, relative = true }), { repeating = true })

bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

local mic_toggle_cmd = [==[sh -c '
wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
if wpctl get-volume @DEFAULT_AUDIO_SOURCE@ | grep -q MUTED; then m=true; else m=false; fi
qs ipc call mic state "$m"
']==]
bind(mainMod .. " + " .. mic_key, hl.dsp.exec_cmd(mic_toggle_cmd))
bind("XF86AudioMicMute", hl.dsp.exec_cmd(mic_toggle_cmd), { locked = true })

-- ── Game Passthrough submap ──────────────────────────────────────────────────
-- Inside "game", ALT+WASD / ALT+SHIFT+WASD / ALT+Tab / ALT+` are NOT bound so
-- games receive 100% of multi-key combos (WASD + Shift + Alt + Ctrl + Space).
-- Auto-enabled when focusing a game window; also toggleable manually via SUPER+F12.
local game_manual_lock = false

local function is_game_window(w)
    if w == nil then return false end
    local ct = tostring(w.content_type or ""):lower()
    if ct == "game" then return true end
    local cls = tostring(w.class or "")
    if cls:match("^steam_app_") then return true end
    if cls == "GeForceNOW" or cls == "gamescope" then return true end
    if cls:lower():match("%.exe$") then return true end
    return false
end

local function toggle_game_passthrough()
    if hl.get_current_submap() == "game" then
        game_manual_lock = false
        hl.dispatch(hl.dsp.submap("reset"))
        hl.exec_cmd("notify-send -t 1500 'Game Passthrough' 'OFF — phím tắt desktop hoạt động lại'")
    else
        game_manual_lock = true
        hl.dispatch(hl.dsp.submap("game"))
        hl.exec_cmd("fcitx5-remote -c")
        hl.exec_cmd("notify-send -t 1500 'Game Passthrough' 'ON — nhả toàn bộ Alt/Ctrl/Shift cho game (SUPER+F12 để tắt)'")
    end
end

bind(mainMod .. " + " .. game_passthrough_key, toggle_game_passthrough)

hl.define_submap("game", function()
    bind(mainMod .. " + " .. game_passthrough_key, toggle_game_passthrough)
    for i = 1, 10 do
        local key = i % 10
        bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    end
    bind(mainMod .. " + " .. fullscreen_key, hl.dsp.window.fullscreen({ mode = 0 }))
    bind(mainMod .. " + " .. close_key, hl.dsp.window.close())
    bind(mainMod .. " + " .. lock_key, hl.dsp.exec_cmd("qs ipc call lock lock"))
    bind(mainMod .. " + " .. launcher_key, hl.dsp.exec_cmd("qs ipc call launcher toggle"))
    bind(mainMod .. " + " .. settings_key, hl.dsp.exec_cmd("qs ipc call settings toggle"))
    bind(mainMod .. " + " .. layout_key, hl.dsp.exec_cmd("fcitx5-remote -t"))
    bind("Print", hl.dsp.exec_cmd("qs ipc call lucidshot toggle"))
    bind(shot_area_key, hl.dsp.exec_cmd("qs ipc call lucidshot toggle"))
    bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
    bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
    bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
    bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
    bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
    bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
    bind("XF86AudioMicMute", hl.dsp.exec_cmd(mic_toggle_cmd), { locked = true })
    bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("sh -c 'brightnessctl set 5%+ && qs ipc call sounds feedback brightness brightnessTick'"), { locked = true, repeating = true })
    bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("sh -c 'brightnessctl set 5%- && qs ipc call sounds feedback brightness brightnessTick'"), { locked = true, repeating = true })
end)

hl.on("window.active", function(w)
    if is_game_window(w) then
        if hl.get_current_submap() ~= "game" then
            hl.dispatch(hl.dsp.submap("game"))
        end
        hl.exec_cmd("fcitx5-remote -c")
    elseif not game_manual_lock and hl.get_current_submap() == "game" then
        hl.dispatch(hl.dsp.submap("reset"))
    end
end)
