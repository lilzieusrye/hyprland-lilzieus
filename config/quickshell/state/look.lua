-- ---- LOOK AND FEEL ----

hl.config({ render = { expand_undersized_textures = false } })
hl.config({
    general = {
        gaps_in = 5,
        gaps_out = {
            top = 10,
            right = 10,
            bottom = 10,
            left = 10,
        },
        border_size = 3,
        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 20,
        blur = {
            enabled = false,
        },
        shadow = {
            enabled = false,
        },
    },
    animations = {
        enabled = true,
    },
})

hl.curve("easeOut", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.0} } })
hl.curve("closeOut", { type = "bezier", points = { {0.22, 1.0}, {0.36, 1.0} } })
hl.curve("closeFade", { type = "bezier", points = { {0.4, 0.0}, {0.2, 1.0} } })

hl.animation({ leaf = "windows", enabled = true, speed = 3, bezier = "easeOut" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 4, bezier = "closeOut", style = "popin 80%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 5, bezier = "closeOut" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 5, bezier = "default" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 4, bezier = "closeFade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "default", style = "slide" })
hl.layer_rule({ name = "qs", match = { namespace = "^(quickshell|notifications|powermenu|powermenu-settings|mediaosd|mediaosd-settings|recorder-osd|todo|wheel|colorpicker|colorpicker-editor)$" }, blur = false, blur_popups = false, ignore_alpha = 0.1 })
require("windows").set_float_new(true)
require("windows").set_own_workspace(true)
