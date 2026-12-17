-- ---- LOOK AND FEEL ----

hl.config({ render = { expand_undersized_textures = false } })
hl.config({
    general = {
        gaps_in = 7,
        gaps_out = {
            top = 5,
            right = 8,
            bottom = 8,
            left = 8,
        },
        border_size = 2,
        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 20,
        blur = {
            enabled = true,
            size = 4,
            passes = 1,
            noise = 0,
            contrast = 1,
            brightness = 1,
            vibrancy = 0,
            vibrancy_darkness = 0,
            ignore_opacity = true,
            new_optimizations = true,
            special = false,
            popups = false,
            variant = "kawase",
            proportional = false,
        },
        shadow = {
            enabled = true,
            range = 4,
            render_power = 3,
        },
    },
    animations = {
        enabled = true,
    },
})

hl.curve("easeOut", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.0} } })

hl.animation({ leaf = "windows", enabled = true, speed = 3, bezier = "easeOut" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3, bezier = "easeOut" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 3, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "default", style = "slidevert" })
hl.layer_rule({ name = "qs", match = { namespace = "^(quickshell|notifications|powermenu|powermenu-settings|mediaosd|mediaosd-settings|recorder-osd|todo|wheel|colorpicker|colorpicker-editor)$" }, blur = true, blur_popups = false, ignore_alpha = 0.1 })
