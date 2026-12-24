-- Docs: https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- To check class name, open the app and run:
-- hyprctl clients

-- Opacity rules for all windows except fullscreen
hl.window_rule({
    match = { class = ".*" },
    opacity = "1.0 override",
})

hl.window_rule({
    match = { class = ".*", fullscreen = true },
    opacity = "1.0 override",
    idle_inhibit = "fullscreen",
})

-- Keep video & image viewers crisp at 100% opacity even when global transparency is lowered
hl.window_rule({
    name = "opaque-media-viewers",
    match = { class = "^(mpv|vlc|imv|loupe|org\\.gnome\\.Loupe|eog|feh|celluloid|swayimg)$" },
    opacity = "1.0 override",
})

-- Picture-in-Picture: auto float, pin across workspaces, tuck to bottom-right
hl.window_rule({
    name = "pip-auto-pin",
    match = { title = "^(Picture-in-Picture|Picture in picture)$" },
    float = true,
    pin = true,
    keep_aspect_ratio = true,
    opacity = "1.0 override",
    size = "(monitor_w*0.26) (monitor_h*0.26)",
    move = "(monitor_w-window_w-20) (monitor_h-window_h-20)",
})

hl.layer_rule({
    match = { namespace = "^(sidepanel|conn-popup)$" },
    blur = true,
    ignore_alpha = 0.1,
})
-- Keep browsers lightweight on Intel iGPU (no extra Hyprland blur/shadow passes on 60fps video frames)
hl.window_rule({
    name = "brave-perf",
    match = { class = "^(brave-browser|chromium|google-chrome|firefox)$" },
    no_blur = true,
    no_shadow = true,
})

-- Games & cloud/remote game streaming: zero compositor overhead, always opaque, block idle/lock while focused
hl.window_rule({
    name = "games-and-stream",
    match = {
        class = "^(GeForceNOW|steam_app_.*|gamescope|moonlight|com\\.moonlight_stream\\.Moonlight|chiaki|chiaki-ng|retroarch|rpcs3|dolphin-emu|pcsx2-qt|duckstation-qt|cemu|yuzu|ryujinx|hl2_linux|cs2|dota2)$",
    },
    content = "game",
    idle_inhibit = "focus",
    opacity = "1.0 override",
    no_blur = true,
    no_shadow = true,
    no_anim = true,
})

hl.window_rule({
    match = { class = "kitty" },
    suppress_event = "maximize",
})

-- Scratchpad floating kitty drawer (SUPER + Z, top-right, slide down from top)
hl.window_rule({
    name = "kitty-scratchpad",
    match = { class = "^kitty-scratch$" },
    float = true,
    animation = "slide top",
    size = "(monitor_w*0.288) (monitor_h*0.658)",
    move = "(monitor_w-window_w-26) (monitor_h*0.068)",
})

-- Scratchpad floating text editor drawer (SUPER + E, top-left — symmetric with kitty, slide down from top)
hl.window_rule({
    name = "editor-scratchpad",
    match = { class = "^org\\.gnome\\.TextEditor$" },
    float = true,
    animation = "slide top",
    size = "(monitor_w*0.288) (monitor_h*0.658)",
    move = "26 (monitor_h*0.068)",
})

-- Native Quickshell Settings floating window (supports SUPER+drag and cross-monitor move)
hl.window_rule({
    name = "quickshell-settings",
    match = { title = "^Hyprland Settings$" },
    float = true,
    center = true,
    size = "1160 740",
    no_blur = true,
})

hl.window_rule({
    name = "file-picker-float",
    match = { class = "^(xdg-desktop-portal-gtk)$" },
    float = true,
    center = true,
    size = "900 600",
})

hl.window_rule({
    name = "float-nm-connection-editor",
    match = { class = "^(nm-connection-editor)$" },
    float = true,
})

hl.window_rule({
    name = "float-open-file",
    match = { title = "^(Open File)$" },
    float = true,
})

hl.window_rule({
    name = "float-save-file",
    match = { title = "^(Save File)$" },
    float = true,
})

hl.layer_rule({
    match = { namespace = "wallpaper-picker" },
    blur = true,
    ignore_alpha = 0.95,
})

hl.layer_rule({
    match = { namespace = "workspace-overview|screenshot-cards|display-switcher" },
    blur = true,
    ignore_alpha = 0.01,
})

hl.layer_rule({
    match = { namespace = "screenshot|dock|audiowave|opacity-switcher" },
    no_anim = true,
    blur = false,
})
