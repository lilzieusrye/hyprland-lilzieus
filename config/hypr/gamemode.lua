-- ~/.config/hypr/gamemode.lua
-- Unified Game Mode controller (single source of truth for hyprland.lua,
-- keybinds.lua SUPER+F1, SidePanel.qml, and Settings AppearancePage.qml).

local M = {}

local home = os.getenv("HOME") or ""
local state_path = home .. "/.config/quickshell/state/gamemode.json"
local look_state = home .. "/.config/quickshell/state/look.lua"
local look_fallback = home .. "/.config/hypr/look.lua"
local border_state = home .. "/.config/quickshell/state/border.lua"
local prev_profile_path = home .. "/.cache/lilzieus/prev-power-profile"
local lw_pause_cmd = "bash " .. home .. "/.config/hypr/scripts/live-wallpaper-pause.sh --once"

function M.is_on()
    local fh = io.open(state_path, "r")
    if not fh then return false end
    local text = fh:read("*a") or ""
    fh:close()
    return text:match('"on"%s*:%s*true') ~= nil
end

function M.write_state(on)
    local tmp = state_path .. ".tmp"
    local fh = io.open(tmp, "w")
    if fh then
        fh:write(on and '{"on":true}' or '{"on":false}')
        fh:close()
        os.rename(tmp, state_path)
    end
end

function M.apply_system(on)
    if on then
        -- Boost power profile to performance (saving previous profile to restore on exit),
        -- prioritize active game window + wineserver I/O & CPU, and pause live wallpaper.
        local win = hl.get_active_window()
        local pid = (win and tonumber(win.pid)) or 0
        local cmd = string.format(
            'sh -c \''
            .. 'if command -v powerprofilesctl >/dev/null 2>&1; then '
            .. '  mkdir -p "%s/.cache/lilzieus"; '
            .. '  if [ ! -f "%s" ]; then '
            .. '    cur="$(powerprofilesctl get 2>/dev/null || echo balanced)"; '
            .. '    printf "%%s\\n" "$cur" > "%s"; '
            .. '  fi; '
            .. '  powerprofilesctl set performance >/dev/null 2>&1 || true; '
            .. 'fi; '
            .. 'if [ "%d" -gt 1 ]; then '
            .. '  ionice -c 2 -n 0 -p "%d" >/dev/null 2>&1 || true; '
            .. '  renice -n -5 -p "%d" >/dev/null 2>&1 || true; '
            .. 'fi; '
            .. 'for wp in $(pgrep -u "$USER" -x wineserver 2>/dev/null); do '
            .. '  ionice -c 2 -n 0 -p "$wp" >/dev/null 2>&1 || true; '
            .. '  renice -n -5 -p "$wp" >/dev/null 2>&1 || true; '
            .. 'done; '
            .. '%s\'',
            home, prev_profile_path, prev_profile_path, pid, pid, pid, lw_pause_cmd
        )
        hl.exec_cmd(cmd)
    else
        -- Restore saved power profile (default: balanced so desktop stays cool) + live wallpaper
        local cmd = string.format(
            'sh -c \''
            .. 'if command -v powerprofilesctl >/dev/null 2>&1; then '
            .. '  prev="balanced"; '
            .. '  if [ -r "%s" ]; then '
            .. '    p="$(cat "%s" 2>/dev/null | tr -d "\\r\\n")"; '
            .. '    [ -n "$p" ] && prev="$p"; '
            .. '    rm -f "%s"; '
            .. '  fi; '
            .. '  powerprofilesctl set "$prev" >/dev/null 2>&1 || true; '
            .. 'fi; '
            .. '%s\'',
            prev_profile_path, prev_profile_path, prev_profile_path, lw_pause_cmd
        )
        hl.exec_cmd(cmd)
    end
end

function M.apply(on, skip_exec)
    if on then
        hl.config({
            animations = { enabled = false },
            decoration = {
                rounding = 0,
                dim_inactive = false,
                blur = { enabled = false },
                shadow = { enabled = false },
            },
            general = {
                gaps_in = 0,
                gaps_out = { top = 0, right = 0, bottom = 0, left = 0 },
                border_size = 0,
                resize_on_border = false,
                hover_icon_on_border = false,
                extend_border_grab_area = 0,
            },
            cursor = {
                hide_on_key_press = false,
                inactive_timeout = 0,
            },
            misc = {
                render_unfocused_fps = 1,
            },
        })
    else
        -- If Game Passthrough submap is active, exit it cleanly too
        if hl.get_current_submap() == "game" then
            hl.dispatch(hl.dsp.submap("reset"))
            if not skip_exec then
                hl.exec_cmd("setsid -f fcitx5 -d --replace >/dev/null 2>&1")
            end
        end

        -- Restore defaults that look.lua doesn't explicitly set
        hl.config({
            general = {
                hover_icon_on_border = true,
                extend_border_grab_area = 15,
            },
            cursor = {
                hide_on_key_press = true,
                inactive_timeout = 3,
            },
            misc = {
                render_unfocused_fps = 15,
            },
        })

        -- Restore saved user look & borders smoothly without jarring `hyprctl reload`
        local lf = io.open(look_state, "r")
        if lf then
            lf:close()
            pcall(dofile, look_state)
        else
            pcall(dofile, look_fallback)
        end

        local w_ok, win = pcall(require, "windows")
        if w_ok and win and win.refresh_rule then
            win.refresh_rule()
        end

        local bf = io.open(border_state, "r")
        if bf then
            bf:close()
            pcall(dofile, border_state)
        end
    end

    if not skip_exec then
        M.apply_system(on)
    end
end

function M.set(on)
    M.write_state(on)
    M.apply(on)
end

return M
