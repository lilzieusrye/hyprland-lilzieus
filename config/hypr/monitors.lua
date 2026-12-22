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

-- 4. Clamshell mode: closing lid while docked disables eDP-1; opening restores it if we disabled it
--    (or runs recover if no external display is active).
local lid_disabled_edp = false

local function has_active_external()
    for _, m in ipairs(hl.get_monitors()) do
        if m.name and not m.name:match("^eDP") and not m.disabled then
            return true
        end
    end
    return false
end

local function is_edp_active()
    for _, m in ipairs(hl.get_monitors()) do
        if m.name == "eDP-1" and not m.disabled then
            return true
        end
    end
    return false
end

pcall(hl.bind, "switch:on:Lid Switch", function()
    if has_active_external() and is_edp_active() then
        lid_disabled_edp = true
        hl.monitor({ output = "eDP-1", disabled = true })
    end
end, { locked = true })

pcall(hl.bind, "switch:off:Lid Switch", function()
    if lid_disabled_edp then
        lid_disabled_edp = false
        hl.monitor({ output = "eDP-1", mode = "highrr", position = "auto", scale = 1, disabled = false })
    elseif not has_active_external() then
        hl.exec_cmd("~/.config/hypr/scripts/display-menu recover")
    end
end, { locked = true })
