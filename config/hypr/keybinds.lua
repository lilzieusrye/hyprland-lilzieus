-- ~/.config/hypr/keybinds.lua
-- Docs: https://wiki.hypr.land/Configuring/Basics/Binds/
--       https://wiki.hypr.land/Configuring/Basics/Dispatchers/

-- Defaults (synced 1:1 with state/binds.lua, KeybindsPage.qml, and README.md).
-- Overrides come from state/binds.lua as kb_* (never reuse
-- terminal/browser — those globals are the program names from hyprland.lua).
local keymap = {
    terminal         = "T",
    launcher         = "A",
    sidepanel        = "N",
    files            = "D",
    browser          = "B",
    close            = "Q",
    lock             = "L",
    power            = "GRAVE",
    settings         = "S",
    wallpapers       = "W",
    colorpicker      = "SHIFT + C",
    fullscreen       = "F",
    opacity          = "O",
    theme            = "period",
    todo             = "C",
    bar              = "SHIFT + W",
    clipboard        = "V",
    layout           = "SHIFT + X",
    float            = "Space",
    shot             = "ALT + GRAVE",
    shot_area        = "SUPER + SHIFT + S",
    mic              = "M",
    overview         = "G",
    scratch_kitty    = "R",
    scratch_editor   = "E",
    display          = "P",
    wallpaper_random = "ALT + W",
    im_toggle        = "ALT + Z",
    game_passthrough = "F1",
}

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

do
    local f = os.getenv("HOME") .. "/.config/quickshell/state/binds.lua"
    local fh = io.open(f, "r")
    local ok, err = false, nil
    if fh then
        fh:close()
        ok, err = pcall(dofile, f)
        if not ok then print("state/binds.lua failed: " .. tostring(err)) end
    end
    for id, default in pairs(keymap) do
        keymap[id] = normalize_key(ok and _G["kb_" .. id] or default)
    end
end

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

bind(mainMod .. " + " .. keymap.terminal,      hl.dsp.exec_cmd(terminal))
bind(mainMod .. " + " .. keymap.scratch_kitty, toggle_scratch_kitty)
bind(mainMod .. " + " .. keymap.scratch_editor, toggle_scratch_editor)
bind(mainMod .. " + " .. keymap.display,       hl.dsp.exec_cmd("qs ipc call display toggle"))
bind(mainMod .. " + " .. keymap.wallpaper_random, hl.dsp.exec_cmd(home .. "/.config/hypr/scripts/wallpaper-random.sh"))
bind(mainMod .. " + " .. keymap.launcher,      hl.dsp.exec_cmd("qs ipc call launcher toggle"))
bind(mainMod .. " + " .. keymap.overview,      hl.dsp.exec_cmd("qs ipc call overview toggle"))
bind(mainMod .. " + " .. keymap.sidepanel,         hl.dsp.exec_cmd("qs ipc call sidepanel toggle"))
bind(mainMod .. " + " .. keymap.files,         hl.dsp.exec_cmd(fileManager))
bind(mainMod .. " + " .. keymap.browser,       hl.dsp.exec_cmd("python3 " .. home .. "/.config/hypr/scripts/default-browser.py"))
bind(mainMod .. " + " .. keymap.close,         hl.dsp.window.close())
bind(mainMod .. " + " .. keymap.lock,          hl.dsp.exec_cmd("qs ipc call lock lock"), { locked = true })
bind(mainMod .. " + " .. keymap.power,         hl.dsp.exec_cmd("qs ipc call powermenu toggle"))
bind(mainMod .. " + " .. keymap.settings,      hl.dsp.exec_cmd("qs ipc call settings toggle"))
bind(mainMod .. " + " .. keymap.wallpapers,    hl.dsp.exec_cmd("qs -n -p ~/.config/quickshell/hyprquickpaper"))
bind(mainMod .. " + " .. keymap.colorpicker, hl.dsp.exec_cmd("qs ipc call colorpicker toggle"))
bind(mainMod .. " + " .. keymap.fullscreen,    hl.dsp.window.fullscreen({ mode = 0 }))
bind(mainMod .. " + " .. keymap.opacity,       hl.dsp.exec_cmd(home .. "/.config/hypr/scripts/opacity.sh"))
bind(mainMod .. " + " .. keymap.theme,         hl.dsp.exec_cmd("python3 " .. home .. "/.config/lilzieus/bin/theme.py toggle"))
bind(mainMod .. " + " .. keymap.todo,          hl.dsp.exec_cmd("qs ipc call todo toggle"))

bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

bind(mainMod .. " + " .. keymap.bar, hl.dsp.exec_cmd("qs ipc call bar toggle"))
bind(mainMod .. " + " .. keymap.clipboard, hl.dsp.exec_cmd("qs ipc call launcher clipboard"))

bind(keymap.shot, hl.dsp.exec_cmd([==[sh -c '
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
qs ipc call screenshot-osd notify "$file"
']==]))
bind(keymap.shot_area, hl.dsp.exec_cmd("qs ipc call screenshot toggle"))
bind("Print", hl.dsp.exec_cmd("qs ipc call screenshot toggle"))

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

bind(keymap.im_toggle, hl.dsp.exec_cmd("fcitx5-remote -t"))

bind(mainMod .. " + " .. keymap.layout, hl.dsp.exec_cmd([==[sh -c '
layouts="$(hyprctl getoption input:kb_layout -j 2>/dev/null | jq -r .str 2>/dev/null)"
if [ "$(printf "%s\n" "$layouts" | tr "," "\n" | grep -c .)" -gt 1 ]; then
    hyprctl switchxkblayout current next
elif command -v fcitx5-remote >/dev/null 2>&1; then
    fcitx5-remote -t
fi
']==]))

bind(mainMod .. " + " .. keymap.float, function()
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

bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("bash " .. home .. "/.config/hypr/scripts/brightness.sh up 5"), { locked = true, submap_universal = true, repeating = true })
bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("bash " .. home .. "/.config/hypr/scripts/brightness.sh down 5"), { locked = true, submap_universal = true, repeating = true })

for i = 1, 10 do
    local key = i % 10
    bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

bind("ALT + Tab", hl.dsp.focus({ workspace = "previous" }))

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

-- Quick toggle between dwindle & built-in scrolling layout (Niri-style) + column width cycling
bind(mainMod .. " + SHIFT + L", function()
    local cur = hl.get_config("general:layout")
    local nxt = (cur == "scrolling") and "dwindle" or "scrolling"
    hl.config({ general = { layout = nxt } })
    hl.exec_cmd("notify-send -t 1500 'Hyprland Layout' 'Switched to " .. nxt .. "'")
end)
bind(mainMod .. " + bracketleft", hl.dsp.layout("colresize -conf"))
bind(mainMod .. " + bracketright", hl.dsp.layout("colresize +conf"))

bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, submap_universal = true, repeating = true })
bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, submap_universal = true, repeating = true })
bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true, submap_universal = true })
bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, submap_universal = true })
bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true, submap_universal = true })
bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true, submap_universal = true })

local mic_toggle_cmd = [==[sh -c '
wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
if wpctl get-volume @DEFAULT_AUDIO_SOURCE@ | grep -q MUTED; then m=true; else m=false; fi
qs ipc call mic state "$m"
']==]
bind(mainMod .. " + " .. keymap.mic, hl.dsp.exec_cmd(mic_toggle_cmd))
bind("XF86AudioMicMute", hl.dsp.exec_cmd(mic_toggle_cmd), { locked = true, submap_universal = true })

-- ── Game Passthrough submap (full Game Mode + input lock) ────────────────────
-- Press SUPER+F1 (or your bound key): enables full Game Mode (disables border
-- drag-resize, compositor FX, dock/bar hover, live wallpaper, fcitx5 & all other
-- Hyprland keybinds) so 100% of keyboard/mouse input goes straight to the game.
-- Press again to restore desktop keybinds, look, and fcitx5.
local game_key_label = mainMod .. "+" .. keymap.game_passthrough

local function toggle_game_passthrough()
    local gm_ok, gamemode = pcall(require, "gamemode")
    if hl.get_current_submap() == "game" then
        hl.dispatch(hl.dsp.submap("reset"))
        hl.exec_cmd("setsid -f fcitx5 -d --replace >/dev/null 2>&1")
        if gm_ok and gamemode then gamemode.set(false) end
        hl.exec_cmd("notify-send -t 1500 'Game Mode' 'OFF'")
    else
        hl.dispatch(hl.dsp.submap("game"))
        hl.exec_cmd("fcitx5-remote -e")
        if gm_ok and gamemode then gamemode.set(true) end
        hl.exec_cmd("notify-send -t 1500 'Game Mode' 'ON (Passthrough) — bấm " .. game_key_label .. " để tắt'")
    end
end

bind(mainMod .. " + " .. keymap.game_passthrough, toggle_game_passthrough)

hl.define_submap("game", function()
    bind(mainMod .. " + " .. keymap.game_passthrough, toggle_game_passthrough)
end)
