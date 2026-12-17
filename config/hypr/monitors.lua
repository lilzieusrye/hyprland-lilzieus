-- monitors.lua (universal Intel/AMD)
-- https://wiki.hypr.land/Configuring/Monitors/
-- Find your monitor names with:  hyprctl monitors

-- 1. Catch-all rule: every connected output (eDP-*, HDMI-*, DP-*, ...)
--    uses its highest refresh rate mode, placed automatically, scale 1.
hl.monitor({ output = "", mode = "highrr", position = "auto", scale = 1 })

-- 2. Optional per-machine overrides written by the Quickshell display settings.
local home = os.getenv("HOME")
if home then
    local path = home .. "/.config/quickshell/state/display.lua"
    local f = io.open(path, "r")
    if f then
        f:close()
        pcall(dofile, path)
    end
end

-- 3. Safeguard: on laptops, never boot into a black screen if external display was unplugged while off.
local function has_drm_match(pattern)
    local p = io.popen("grep -lx connected " .. pattern .. " 2>/dev/null")
    if not p then return false end
    local line = p:read("*l")
    p:close()
    return line ~= nil
end

if has_drm_match("/sys/class/drm/card*-eDP-*/status")
   and not has_drm_match("/sys/class/drm/card*-HDMI-*/status")
   and not has_drm_match("/sys/class/drm/card*-DP-*/status") then
    hl.monitor({ output = "eDP-1", mode = "highrr", position = "0x0", scale = 1, disabled = false })
end

hl.on("monitor.removed", function(m)
    if m.name and (m.name:match("^HDMI") or m.name:match("^DP")) then
        hl.exec_cmd("~/.config/hypr/scripts/display-menu recover")
    end
end)
