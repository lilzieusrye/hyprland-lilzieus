-- ~/.config/hypr/windows.lua
-- Floating window helpers: new windows open centered at 85% (Settings > Appearance >
-- FLOAT NEW WINDOWS), a new app gets its own workspace, SUPER + arrows tile a floating
-- window, dragging snaps to edges, and a clicked notification leads to its app.

local M = {}

-- Window classes of games and game streaming (also used by rules.lua)
M.games = "GeForceNOW|steam_app_.*|gamescope|moonlight|com\\.moonlight_stream\\.Moonlight|chiaki|chiaki-ng|retroarch|rpcs3|dolphin-emu|pcsx2-qt|duckstation-qt|cemu|yuzu|ryujinx|hl2_linux|cs2|dota2"

-- Scratchpad drawers: window class -> toggle function (filled in by keybinds.lua)
M.drawers = {}

-- Where a floating window goes back to on SUPER + Down, by window address
local saved = {}

-- Magnetic edges while dragging a floating window. respect_gaps keeps the usual gaps.
hl.config({ general = { snap = {
    enabled = true,
    window_gap = 16,
    monitor_gap = 16,
    respect_gaps = true,
} } })

---- NEW WINDOWS ----

-- Dialogs are already floating when rules run, so float = false leaves them alone.
-- Loaded before rules.lua, so its own sizes (scratchpads, PiP, Settings) win over this one.
local new_window_rule = hl.window_rule({
    name = "float-new-windows",
    match = {
        float = false,
        class = "negative:^(nm-connection-editor|" .. M.games .. ")$",
        title = "negative:^(Open File|Save File)$",
    },
    float = true,
    size = "(monitor_w*0.85) (monitor_h*0.85)",
    move = "(monitor_w*0.075) (monitor_h*0.075-10)",
})

local float_new = true

-- Tiling is the whole point of the scrolling layout, so new windows tile there.
local function refresh_rule()
    new_window_rule:set_enabled(float_new and hl.get_config("general:layout") ~= "scrolling")
end
M.refresh_rule = refresh_rule

function M.set_float_new(on)
    float_new = on
    refresh_rule()
end

function M.set_layout(name)
    hl.config({ general = { layout = name } })
    refresh_rule()
end

---- SUPER + SPACE / SUPER + ARROWS ----

local function center_rect(mon)
    local sw, sh = mon.width / mon.scale, mon.height / mon.scale
    if mon.transform % 2 == 1 then sw, sh = sh, sw end
    local w, h = math.floor(sw * 0.85), math.floor(sh * 0.85)
    return {
        x = mon.x + math.floor((sw - w) / 2),
        y = mon.y + math.max(36, math.floor((sh - h) / 2) - 10),
        w = w,
        h = h,
    }
end

-- Every spot a window can be tiled to. Halves and quarters line up with tiled windows:
-- same outer gaps, same inner gap, border drawn outside the window box.
local function slots(mon)
    local sw, sh = mon.width / mon.scale, mon.height / mon.scale
    if mon.transform % 2 == 1 then sw, sh = sh, sw end
    local res = mon.reserved
    local out = hl.get_config("general:gaps_out")
    local gap = hl.get_config("general:gaps_in")
    local b = hl.get_config("general:border_size")

    local x1 = mon.x + res.left + out.left
    local y1 = mon.y + res.top + out.top
    local x2 = mon.x + sw - res.right - out.right
    local y2 = mon.y + sh - res.bottom - out.bottom
    local xm, ym = (x1 + x2) / 2, (y1 + y2) / 2

    local function box(l, t, r, bt)
        l, t, r, bt = math.floor(l + b), math.floor(t + b), math.floor(r - b), math.floor(bt - b)
        return { x = l, y = t, w = r - l, h = bt - t }
    end
    local L, R = xm - gap.right, xm + gap.left
    local T, B = ym - gap.bottom, ym + gap.top
    return {
        center   = center_rect(mon),
        left     = box(x1, y1, L, y2),
        right    = box(R, y1, x2, y2),
        topleft  = box(x1, y1, L, T),
        topright = box(R, y1, x2, T),
        botleft  = box(x1, B, L, y2),
        botright = box(R, B, x2, y2),
    }
end

-- Next spot for each arrow; "back" returns to where the window was before.
local NEXT = {
    left  = { default = "left",   topright = "topleft", botright = "botleft" },
    right = { default = "right",  topleft = "topright", botleft = "botright" },
    up    = { default = "center", left = "topleft", right = "topright", botleft = "topleft", botright = "topright" },
    down  = { default = "back",   topleft = "botleft", topright = "botright" },
}

local function rect(w)
    return { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y }
end

local function same(a, b)
    return math.abs(a.x - b.x) <= 2 and math.abs(a.y - b.y) <= 2
        and math.abs(a.w - b.w) <= 2 and math.abs(a.h - b.h) <= 2
end

local function place(sel, r)
    hl.dispatch(hl.dsp.window.resize({ x = r.w, y = r.h, relative = false, window = sel }))
    hl.dispatch(hl.dsp.window.move({ x = r.x, y = r.y, relative = false, window = sel }))
end

-- SUPER + Space: tiled <-> floating at 85%
function M.toggle_float()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    local w, mon = hl.get_active_window(), hl.get_active_monitor()
    if w ~= nil and mon ~= nil and w.floating then
        place("address:" .. w.address, center_rect(mon))
    end
end

-- SUPER + arrows
function M.snap(dir)
    local w = hl.get_active_window()
    if w == nil or w.monitor == nil or w.fullscreen ~= 0 then return end
    local sel = "address:" .. w.address
    local spots = slots(w.monitor)
    local cur = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y, tiled = not w.floating }

    local here
    if w.floating then
        for name, r in pairs(spots) do
            if same(cur, r) then here = name end
        end
    end

    local to = NEXT[dir][here] or NEXT[dir].default
    if to == here then return end
    if to == "back" then
        local old = saved[w.address]
        saved[w.address] = nil
        if old == nil then
            if here == nil or here == "center" then return end
            old = spots.center   -- snapped before a config reload: nothing remembered
        end
        if old.tiled then
            hl.dispatch(hl.dsp.window.float({ action = "disable", window = sel }))
        else
            place(sel, old)
        end
        return
    end

    if here == nil or here == "center" then saved[w.address] = cur end
    if cur.tiled then hl.dispatch(hl.dsp.window.float({ action = "enable", window = sel })) end
    place(sel, spots[to])
end

---- ALT + SHIFT + WASD ----

-- The nearest floating window that lies fully on that side of w
local function neighbor(w, dir)
    local axis, across = "x", "y"
    if dir == "up" or dir == "down" then axis, across = "y", "x" end
    local best, dist
    for _, o in ipairs(hl.get_workspace_windows(w.workspace)) do
        if o.address ~= w.address and o.floating and not o.pinned and M.drawers[o.class] == nil then
            local first, second = w, o
            if dir == "left" or dir == "up" then first, second = o, w end
            local gap = second.at[axis] - (first.at[axis] + first.size[axis])
            local overlap = math.min(w.at[across] + w.size[across], o.at[across] + o.size[across])
                - math.max(w.at[across], o.at[across])
            if gap >= 0 and overlap > 0 and (dist == nil or gap < dist) then best, dist = o, gap end
        end
    end
    return best
end

-- Move a window: tiled ones as usual; a floating one trades places with the window on
-- that side, or snaps like SUPER + arrows when there is none.
function M.move(dir)
    local w = hl.get_active_window()
    if w == nil or w.workspace == nil or w.fullscreen ~= 0 then return end
    if not w.floating then
        hl.dispatch(hl.dsp.window.move({ direction = dir }))
        return
    end
    local o = neighbor(w, dir)
    if o == nil then return M.snap(dir) end
    local a, b = rect(w), rect(o)
    place("address:" .. w.address, b)
    place("address:" .. o.address, a)
    -- Take the mouse along, or the next nudge would focus the other window. Mid-animation
    -- that one is still under the new mouse spot, so focus has to be set again.
    hl.dispatch(hl.dsp.cursor.move({ x = b.x + b.w // 2, y = b.y + b.h // 2 }))
    hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
end

---- NEW APP: NEXT TO THE OTHERS, OR ON ITS OWN WORKSPACE ----

local own_workspace = true
local sent = {}   -- window address -> { from, to }: apps moved to a workspace of their own

function M.set_own_workspace(on)
    own_workspace = on
end

-- Next workspace without windows, after this one first; nil when all 10 are taken.
local function empty_workspace(from)
    for step = 1, 9 do
        local id = (math.max(from, 1) - 1 + step) % 10 + 1
        local ws = hl.get_workspace(id)
        if ws == nil or (ws.is_empty and not ws.active) then return id end
    end
end

local function at_85(w)
    local r = center_rect(w.monitor)
    return w.floating and math.abs(w.size.x - r.w) <= 2 and math.abs(w.size.y - r.h) <= 2
end

-- Splash screens and dialogs; a window snapped to a half or a quarter is bigger than this
local function is_small(w)
    return w.floating and w.size.x <= center_rect(w.monitor).w * 0.4
end

local function same_app(a, b)
    return a.class == b.class or a.pid == b.pid
end

local function is_portal(w)
    return w.class:find("^xdg%-desktop%-portal") ~= nil
end

-- How many pixels of a spot the given windows cover
local function covered(spot, windows)
    local area = 0
    for _, o in ipairs(windows) do
        local r = rect(o)
        local dx = math.min(spot.x + spot.w, r.x + r.w) - math.max(spot.x, r.x)
        local dy = math.min(spot.y + spot.h, r.y + r.h) - math.max(spot.y, r.y)
        if dx > 0 and dy > 0 then area = area + dx * dy end
    end
    return area
end

-- Put a new window next to apps that are not at 85%: tiled like them, or snapped like them.
local function join(w, others)
    local sel = "address:" .. w.address
    for _, o in ipairs(others) do
        if not o.floating then
            hl.dispatch(hl.dsp.window.float({ action = "disable", window = sel }))
            return
        end
    end

    local spots = slots(w.monitor)
    for _, name in ipairs({ "right", "left", "topright", "botright", "topleft", "botleft" }) do
        if covered(spots[name], others) == 0 then return place(sel, spots[name]) end
    end

    -- Nothing free: split the half used last, the new window goes below
    local host, host_side
    for _, o in ipairs(others) do
        for _, side in ipairs({ "left", "right" }) do
            if same(rect(o), spots[side]) and (host == nil or o.focus_history_id < host.focus_history_id) then
                host, host_side = o, side
            end
        end
    end
    if host ~= nil then
        place("address:" .. host.address, spots["top" .. host_side])
        return place(sel, spots["bot" .. host_side])
    end
    -- Sized by hand, or four quarters: the half that hides the least
    place(sel, covered(spots.left, others) < covered(spots.right, others) and spots.left or spots.right)
end

hl.on("window.open", function(w)
    local ws = w.workspace
    if hl.get_config("general:layout") == "scrolling" then return end
    if ws == nil or ws.special or w.monitor == nil then return end
    -- Only real app windows: tiled, or opened at 85% by the rule above. Dialogs, drawers,
    -- PiP and Settings float at a size of their own.
    if w.content_type == "game" or is_portal(w) or not (at_85(w) or not w.floating) then return end

    local full, loose, stay = {}, {}, false
    for _, o in ipairs(hl.get_workspace_windows(ws)) do
        if o.address ~= w.address and not o.pinned and M.drawers[o.class] == nil
            and not is_portal(o) and o.title ~= "Hyprland Settings" then
            if o.content_type == "game" then return end   -- never pull the user out of a game
            if o.fullscreen ~= 0 or at_85(o) then
                full[#full + 1] = o
                stay = stay or same_app(o, w)             -- windows of one app stay together
            elseif not (is_small(o) and same_app(o, w)) then   -- a small one is its splash screen
                loose[#loose + 1] = o
            end
        end
    end
    -- An app that is tiled, snapped or resized leaves room: the new one joins it.
    -- A small dialog of a full-size app does not count.
    local others = {}
    for _, o in ipairs(loose) do
        local dialog = false
        for _, f in ipairs(full) do dialog = dialog or (is_small(o) and same_app(o, f)) end
        if not dialog then others[#others + 1] = o end
    end
    if #others > 0 then
        if w.floating then join(w, others) end
        return
    end

    local to = own_workspace and not stay and #full > 0 and empty_workspace(ws.id)
    if not to then return end

    local cur = hl.get_active_workspace()
    sent[w.address] = { from = ws.id, to = to }
    hl.dispatch(hl.dsp.window.move({
        workspace = to,
        follow = cur ~= nil and cur.id == ws.id,
        window = "address:" .. w.address,
    }))
end)

-- Closing that app goes back to where it was opened, instead of leaving an empty workspace
local function return_from(trip)
    hl.timer(function()
        local cur, from = hl.get_active_workspace(), hl.get_workspace(trip.from)
        if cur ~= nil and cur.id == trip.to and cur.is_empty and from ~= nil and not from.is_empty then
            hl.dispatch(hl.dsp.focus({ workspace = trip.from }))
        end
    end, { timeout = 50, type = "oneshot" })
end

hl.on("window.close", function(w)
    if w == nil then return end
    saved[w.address] = nil
    local trip = sent[w.address]
    sent[w.address] = nil
    if trip ~= nil then return_from(trip) end
end)

---- CLICKED NOTIFICATION ----

-- 0 = the class is one of the names, 1 = it contains one as whole words, nil = no match.
-- Names come from SidePanel.qml: lower case, with "-" for everything but letters and digits.
local function match_app(w, names)
    local class = "-" .. w.class:lower():gsub("[^a-z0-9]+", "-") .. "-"
    local best
    for _, name in ipairs(names) do
        if class == "-" .. name .. "-" then return 0 end
        if class:find("-" .. name .. "-", 1, true) then best = 1 end
    end
    return best
end

-- Go to the app's window: the one asking for attention, else the last one used.
function M.focus_app(names)
    local urgent = hl.get_urgent_window()
    local best, rank
    for _, w in ipairs(hl.get_windows()) do
        local m = w.workspace ~= nil and match_app(w, names)
        if m then
            local asks = urgent ~= nil and urgent.address == w.address
            local r = asks and -1 or m * 1000 + w.focus_history_id
            if rank == nil or r < rank then best, rank = w, r end
        end
    end
    if best == nil then return end
    if best.workspace.special and M.drawers[best.class] ~= nil then
        M.drawers[best.class]()
    else
        hl.dispatch(hl.dsp.focus({ window = "address:" .. best.address }))
    end
end

return M
