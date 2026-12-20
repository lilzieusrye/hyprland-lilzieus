-- ~/.config/hypr/look.lua
---- LOOK AND FEEL ----
local colors = { active = "rgba(FFFFFFFF)", inactive = "rgba(33333366)" }
local ok, c = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/colors.lua")
if ok and type(c) == "table" then colors = c end

hl.config({ render = { expand_undersized_textures = false } })
hl.config({
    general = {
        gaps_in = 5,
        gaps_out = {
            top = 6,
            right = 10,
            bottom = 10,
            left = 10,
        },
        border_size = 1,
        col = {
            active_border   = colors.active,
            inactive_border = colors.inactive,
        },
        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 12,
        rounding_power = 2.6,
        dim_inactive = true,
        dim_strength = 0.08,
        blur = {
            enabled = true,
            size = 6,
            passes = 2,
            noise = 0.02,
            contrast = 1.0,
            brightness = 0.96,
            vibrancy = 0.35,
            vibrancy_darkness = 0.25,
            ignore_opacity = true,
            new_optimizations = true,
        },
        shadow = {
            enabled = true,
            range = 14,
            render_power = 3,
            offset = { 0, 4 },
            color = "rgba(05070bcc)",
            color_inactive = "rgba(05070b55)",
        },
    },
    animations = {
        enabled = true,
    },
})

hl.curve("easeOutExpo",   { type = "bezier", points = { {0.16, 1.0}, {0.3, 1.0} } })
hl.curve("easeOutQuint",  { type = "bezier", points = { {0.23, 1.0}, {0.32, 1.0} } })
hl.curve("closeOut",      { type = "bezier", points = { {0.22, 1.0}, {0.36, 1.0} } })
hl.curve("closeFade",     { type = "bezier", points = { {0.4, 0.0}, {0.2, 1.0} } })
hl.curve("springSoft",    { type = "bezier", points = { {0.12, 1.0}, {0.22, 1.04} } })

hl.animation({ leaf = "windows",     enabled = true, speed = 5, bezier = "springSoft", style = "popin 88%" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 5, bezier = "easeOutExpo", style = "popin 88%" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 4, bezier = "closeOut", style = "popin 84%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 5, bezier = "easeOutQuint" })
hl.animation({ leaf = "border",      enabled = true, speed = 6, bezier = "easeOutQuint" })
hl.animation({ leaf = "fade",        enabled = true, speed = 4, bezier = "easeOutQuint" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 4, bezier = "closeFade" })
hl.animation({ leaf = "layers",      enabled = true, speed = 4, bezier = "easeOutExpo", style = "fade" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 5, bezier = "easeOutExpo", style = "slidefadevert 15%" })
