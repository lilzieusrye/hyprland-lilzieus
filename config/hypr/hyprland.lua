-- ~/.config/hypr/hyprland.lua
-- Docs: https://wiki.hypr.land/Configuring/Start/

---- MY PROGRAMS ----

mainMod    = "SUPER"
terminal   = "kitty -1"
fileManager = "nautilus --new-window"
browser    = "brave-browser-stable"

-- Overrides written by Quickshell (Settings > Configs): mainMod, browser.
-- Must load before keybinds.lua, which reads these globals when binding.
do
    local f = os.getenv("HOME") .. "/.config/quickshell/state/prefs.lua"
    local fh = io.open(f, "r")
    if fh then
        fh:close()
        local ok, err = pcall(dofile, f)
        if not ok then print("state/prefs.lua failed: " .. tostring(err)) end
    end
end

---- AUTOSTART ----

hl.on("hyprland.start", function()
    hl.exec_cmd("sh -c 'dbus-update-activation-environment --systemd PATH DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE XDG_CONFIG_HOME DCONF_PROFILE QT_QPA_PLATFORM QT_QPA_PLATFORMTHEME QT_IM_MODULE QT_IM_MODULES XCURSOR_THEME XCURSOR_SIZE HYPRCURSOR_THEME HYPRCURSOR_SIZE MOZ_ENABLE_WAYLAND ELECTRON_OZONE_PLATFORM_HINT BROWSER && systemctl --user restart xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-desktop-portal'")
    hl.exec_cmd("~/.config/hypr/scripts/display-menu recover")
    hl.exec_cmd("sh -c 'pkill -x hypridle 2>/dev/null || true; exec env -u LD_LIBRARY_PATH ~/.local/bin/hypridle'")
    hl.exec_cmd("fcitx5 -d --replace")
    -- hl.exec_cmd("dunst") replaced with quickshell
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd("python3 ~/.config/lilzieus/bin/bt-agent.py")
    -- hl.exec_cmd("nm-applet")
    hl.exec_cmd('sh -c \'rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/db"; setsid -f wl-paste --type text --watch cliphist store >/dev/null 2>&1; setsid -f wl-paste --type image --watch cliphist store >/dev/null 2>&1\'')
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("hyprsunset")
    hl.exec_cmd("~/.config/hypr/scripts/wallpaper-restore.sh")
    hl.exec_cmd("~/.config/hypr/scripts/live-wallpaper-pause.sh")
    hl.exec_cmd("QS_ICON_THEME=Papirus qs")
end)

---- ENVIRONMENT VARIABLES ----

-- Fcitx5 on Wayland: GTK3/4 & Chromium/Brave use native text-input-v3 (do NOT set GTK_IM_MODULE).
-- Keep XMODIFIERS & SDL_IM_MODULE empty so XWayland/Wine/Proton games never get hooked by fcitx5 XIM.
hl.env("XMODIFIERS", "")
hl.env("QT_IM_MODULE", "fcitx")
hl.env("QT_IM_MODULES", "wayland;fcitx")
hl.env("XCURSOR_THEME", "Lilzieus-Obsidian")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Lilzieus-Obsidian")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QT_QPA_PLATFORMTHEME", "gtk3")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("BROWSER", browser)

---- INPUT ----

hl.config({
    input = {
        kb_layout = "us",
        follow_mouse = 1,
        sensitivity = 0.5,
        repeat_rate = 32,
        repeat_delay = 320,
        touchpad = {
            natural_scroll = false,
            tap_to_click = true,
        },
    },
    gestures = {
        workspace_swipe_distance = 220,
        workspace_swipe_cancel_ratio = 0.25,
        workspace_swipe_min_speed_to_force = 15,
        workspace_swipe_create_new = true,
        workspace_swipe_forever = false,
        workspace_swipe_direction_lock = true,
        workspace_swipe_invert = true,
    },
})

-- 3-finger horizontal touchpad swipe: 1 workspace per swipe
hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

-- 3-finger vertical touchpad swipe: up opens Workspace Overview, down closes it
hl.gesture({
    fingers = 3,
    direction = "up",
    action = function()
        hl.exec_cmd("qs ipc call overview open")
    end,
})
hl.gesture({
    fingers = 3,
    direction = "down",
    action = function()
        hl.exec_cmd("qs ipc call overview close")
    end,
})

-- LAYOUT
hl.config({
    dwindle = { preserve_split = true },
})
hl.config({
    master = { new_status = "master" },
})
hl.config({
    scrolling = {
        column_width = 0.6,
        explicit_column_widths = "0.333, 0.5, 0.667, 1.0",
        fullscreen_on_one_column = true,
        follow_focus = 1,
    },
})

-- MISC, RENDER, XWAYLAND & DEBUG
hl.config({
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        allow_session_lock_restore = true,
        animate_manual_resizes = false,
        animate_mouse_windowdragging = false,
        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
    },
    render = {
        direct_scanout = 1,
        new_render_scheduling = true,
    },
    xwayland = {
        force_zero_scaling = true,
    },
    debug = {
        vfr = true,
        disable_logs = true,
    },
})

do
    local f = os.getenv("HOME") .. "/.config/quickshell/state/devices.lua"
    local fh = io.open(f, "r")
    if fh then
        fh:close()
        local ok, err = pcall(dofile, f)
        if not ok then print("state/devices.lua failed: " .. tostring(err)) end
    end
end

---- SPLIT-OUT FILES ----

require("monitors")
require("keybinds")
require("rules")
do
    local home = os.getenv("HOME") or ""
    local look_state = home .. "/.config/quickshell/state/look.lua"
    local fh = io.open(look_state, "r")
    if fh then
        fh:close()
        local ok, err = pcall(dofile, look_state)
        if not ok then
            print("state/look.lua failed: " .. tostring(err))
            require("look")
        end
    else
        require("look")
    end

    local border_state = home .. "/.config/quickshell/state/border.lua"
    local bf = io.open(border_state, "r")
    if bf then
        bf:close()
        local ok, err = pcall(dofile, border_state)
        if not ok then print("state/border.lua failed: " .. tostring(err)) end
    end

    -- Dynamic cursors plugin (compiled locally for Hyprland 0.57.2)
    local dc_so = home .. "/.local/opt/hyprland-0.57.2/plugins/dynamic-cursors.so"
    local dcf = io.open(dc_so, "r")
    if dcf then
        dcf:close()
        pcall(hl.plugin.load, dc_so)
        if hl.plugin and hl.plugin.dynamic_cursors then
            hl.config({
                plugin = {
                    dynamic_cursors = {
                        enabled = true,
                        mode = "rotate",
                        threshold = 2,
                        rotate = {
                            length = 24,
                            offset = 0.0,
                        },
                        shake = {
                            enabled = true,
                            threshold = 6.0,
                            base = 3.5,
                            speed = 3.5,
                            timeout = 1500,
                        },
                    },
                },
            })
        end
    end
end
