#!/usr/bin/env python3
"""
Dynamically builds and smoothly crossfades the Lilzieus-Obsidian rounded-triangle
cursor theme to match the active theme colors.
Uses A/B theme ping-pong (Lilzieus-Obsidian-A <-> Lilzieus-Obsidian-B) so Hyprland
never flashes Adwaita, and crossfades smoothly across ~10 eased vector frames (~24ms/compile).
"""
import json, os, shutil, struct, subprocess, sys, time
import cairo
import gi
gi.require_version("Rsvg", "2.0")
from gi.repository import Rsvg

HOME = os.path.expanduser("~")
BASE_NAME = "Lilzieus-Obsidian"
CACHE_DIR = os.path.join(HOME, ".cache/lilzieus")
COLORS_JSON = os.path.join(CACHE_DIR, "cursor-colors.json")
STAMP_FILE = os.path.join(CACHE_DIR, "cursor-last-color")
SLOT_FILE = os.path.join(CACHE_DIR, "cursor-slot")
BUILD_DIR = os.path.join(CACHE_DIR, "cursor-build")
SVG_DIR = os.path.join(BUILD_DIR, "svgs")
HC_SRC = os.path.join(BUILD_DIR, "hc_src")
HC_OUT = os.path.join(BUILD_DIR, "hc_out")
ICONS_DIR = os.path.join(HOME, ".local/share/icons")
INSTALL_DIR = os.path.join(ICONS_DIR, BASE_NAME)
HYPRCURSOR_UTIL = os.path.join(HOME, ".local/opt/hyprland-0.57.2/bin/hyprcursor-util")
HYPRCTL = os.path.join(HOME, ".local/opt/hyprland-0.57.2/bin/hyprctl")
CURSOR_SIZE = 24


def hex_to_rgb(h):
    h = h.lstrip("#").strip()
    if len(h) != 6:
        return (185, 195, 255)
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def rgb_to_hex(rgb):
    return "#{:02x}{:02x}{:02x}".format(*(max(0, min(255, int(round(c)))) for c in rgb))


def mix(c1, c2, t):
    return tuple(c1[i] * (1 - t) + c2[i] * t for i in range(3))


def ease_out_cubic(t):
    return 1.0 - (1.0 - t) ** 3


def load_palette():
    accent_hex = "#b9c3ff"
    bg_hex = "#0d0e13"
    for path in (COLORS_JSON, os.path.join(CACHE_DIR, "quickshell-theme.json")):
        if os.path.exists(path):
            try:
                data = json.load(open(path))
                if isinstance(data.get("accent"), str) and data["accent"].startswith("#"):
                    accent_hex = data["accent"]
                if isinstance(data.get("bg"), str) and data["bg"].startswith("#"):
                    bg_hex = data["bg"]
                break
            except Exception:
                pass
    acc = hex_to_rgb(accent_hex)
    bg = hex_to_rgb(bg_hex)
    fill_hex = rgb_to_hex(mix(bg, acc, 0.34))
    stroke_hex = rgb_to_hex(mix(acc, (255, 255, 255), 0.14))
    return stroke_hex, fill_hex


def make_defs(stroke, fill):
    return f"""<defs>
  <linearGradient id="fill_g" x1="0" y1="0" x2="0.4" y2="1">
    <stop offset="0%" stop-color="{fill}" stop-opacity="0.96"/>
    <stop offset="100%" stop-color="{fill}" stop-opacity="0.88"/>
  </linearGradient>
  <filter id="sh" x="-20%" y="-20%" width="140%" height="140%">
    <feDropShadow dx="0" dy="0.6" stdDeviation="0.6" flood-color="#000000" flood-opacity="0.35"/>
  </filter>
</defs>"""


def wrap_svg(body, stroke, fill, size=32):
    return f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
{make_defs(stroke, fill)}
<g filter="url(#sh)">
{body}
</g>
</svg>'''


def build_cursor_defs(stroke, fill):
    default_body = f'''
  <path d="M 6.0 5.6
           C 6.0 3.7, 8.2 2.8, 9.7 4.0
           L 24.4 15.6
           C 26.0 16.9, 25.3 19.5, 23.2 19.8
           C 17.8 20.6, 13.7 22.8, 10.6 26.9
           C 9.2 28.7, 6.0 27.7, 6.0 25.4
           Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="2.45" stroke-linejoin="round" stroke-linecap="round"/>
'''

    small_arrow = f'''
  <path d="M 4.6 4.4
           C 4.6 3.0, 6.2 2.3, 7.3 3.2
           L 18.2 11.9
           C 19.4 12.9, 18.9 14.8, 17.3 15.0
           C 13.3 15.6, 10.3 17.2, 8.0 20.3
           C 6.9 21.7, 4.6 20.9, 4.6 19.2
           Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="2.05" stroke-linejoin="round" stroke-linecap="round"/>
'''

    pointer_body = f'''
  <path d="M 11.0 13.2
           L 11.0 5.3
           C 11.0 4.0, 12.0 3.3, 13.0 3.3
           C 14.0 3.3, 14.9 4.0, 14.9 5.3
           L 14.9 11.5
           C 15.4 10.9, 16.2 10.6, 17.0 10.7
           C 17.9 10.8, 18.6 11.4, 18.8 12.2
           C 19.4 11.7, 20.2 11.5, 21.0 11.7
           C 21.8 11.9, 22.4 12.6, 22.5 13.4
           C 23.1 13.1, 23.9 13.2, 24.4 13.6
           C 25.0 14.1, 25.3 14.9, 25.2 15.8
           L 24.8 20.5
           C 24.5 24.4, 22.2 27.6, 18.5 28.0
           L 14.6 28.0
           C 11.8 28.0, 9.7 26.2, 8.4 23.5
           L 5.8 18.5
           C 5.2 17.4, 5.5 16.0, 6.5 15.3
           C 7.5 14.7, 8.8 15.0, 9.6 16.0
           L 11.0 17.8 Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="2.0" stroke-linejoin="round" stroke-linecap="round"/>
  <path d="M 14.9 12.8 L 14.9 16.6 M 18.7 13.3 L 18.6 16.8 M 22.2 14.3 L 22.0 17.2"
        fill="none" stroke="{stroke}" stroke-opacity="0.35" stroke-width="1.1" stroke-linecap="round"/>
'''

    text_body = f'''
  <path d="M 11.5 5.5 C 13.6 5.5, 14.8 6.3, 15.0 7.6 L 15.0 24.4 C 14.8 25.7, 13.6 26.5, 11.5 26.5
           M 20.5 5.5 C 18.4 5.5, 17.2 6.3, 17.0 7.6 L 17.0 24.4 C 17.2 25.7, 18.4 26.5, 20.5 26.5"
        fill="none" stroke="{stroke}" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M 11.5 5.5 C 13.7 5.5, 15.2 6.3, 16.0 7.8 C 16.8 6.3, 18.3 5.5, 20.5 5.5
           M 16.0 7.4 L 16.0 24.6
           M 11.5 26.5 C 13.7 26.5, 15.2 25.7, 16.0 24.2 C 16.8 25.7, 18.3 26.5, 20.5 26.5"
        fill="none" stroke="{fill}" stroke-width="2.0" stroke-linecap="round" stroke-linejoin="round"/>
'''

    crosshair_body = f'''
  <path d="M 16 5 L 16 12.8 M 16 19.2 L 16 27 M 5 16 L 12.8 16 M 19.2 16 L 27 16"
        stroke="{stroke}" stroke-width="4.0" stroke-linecap="round"/>
  <path d="M 16 5 L 16 12.8 M 16 19.2 L 16 27 M 5 16 L 12.8 16 M 19.2 16 L 27 16"
        stroke="{fill}" stroke-width="1.8" stroke-linecap="round"/>
  <circle cx="16" cy="16" r="1.4" fill="none" stroke="{stroke}" stroke-width="0.9" stroke-opacity="0.7"/>
'''

    cell_body = f'''
  <path d="M 13.4 6.5 L 18.6 6.5 L 18.6 13.4 L 25.5 13.4 L 25.5 18.6 L 18.6 18.6 L 18.6 25.5 L 13.4 25.5 L 13.4 18.6 L 6.5 18.6 L 6.5 13.4 L 13.4 13.4 Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.95" stroke-linejoin="round"/>
'''

    grab_body = f'''
  <path d="M 10.6 14.5 L 10.2 8.2 C 10.1 7.0, 11.0 6.3, 11.9 6.3 C 12.8 6.3, 13.5 7.0, 13.6 8.0 L 14.0 13.0
           L 14.3 6.2 C 14.3 5.1, 15.2 4.4, 16.1 4.4 C 17.0 4.4, 17.8 5.1, 17.8 6.2 L 17.8 12.8
           L 18.5 7.2 C 18.6 6.1, 19.5 5.5, 20.4 5.6 C 21.3 5.7, 21.9 6.5, 21.8 7.5 L 21.3 13.8
           L 22.4 10.0 C 22.7 9.0, 23.6 8.6, 24.4 8.9 C 25.2 9.2, 25.6 10.1, 25.4 11.1 L 24.1 19.6
           C 23.5 24.2, 20.9 27.6, 16.9 27.8 L 13.8 27.8
           C 10.9 27.8, 9.0 25.8, 7.6 22.8 L 5.6 18.2 C 5.1 17.1, 5.5 15.9, 6.5 15.4 C 7.5 15.0, 8.6 15.4, 9.3 16.4 L 10.6 18.3 Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.9" stroke-linejoin="round" stroke-linecap="round"/>
'''

    grabbing_body = f'''
  <path d="M 9.6 14.0 C 9.6 12.4, 10.7 11.4, 12.0 11.5 C 12.6 11.5, 13.1 11.8, 13.4 12.2
           C 13.8 11.2, 14.8 10.6, 15.9 10.7 C 16.7 10.8, 17.3 11.2, 17.7 11.8
           C 18.2 11.1, 19.1 10.8, 20.1 11.0 C 20.9 11.2, 21.5 11.8, 21.7 12.6
           C 22.4 12.2, 23.3 12.3, 24.0 12.9 C 24.7 13.5, 25.0 14.5, 24.8 15.6 L 24.3 19.8
           C 23.8 24.0, 21.3 27.2, 17.5 27.4 L 13.8 27.4
           C 10.8 27.4, 8.8 25.4, 7.7 22.5 L 6.5 18.6 C 6.0 17.2, 6.6 15.8, 7.8 15.4 C 8.5 15.1, 9.1 15.3, 9.6 15.8 Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.95" stroke-linejoin="round" stroke-linecap="round"/>
  <path d="M 13.5 12.8 L 13.5 17.2 M 17.6 12.4 L 17.5 17.2 M 21.5 13.4 L 21.3 17.5"
        fill="none" stroke="{stroke}" stroke-opacity="0.35" stroke-width="1.1" stroke-linecap="round"/>
'''

    resize_h = f'''
  <path d="M 4.2 16 L 10.4 10.4 L 10.4 13.6 L 21.6 13.6 L 21.6 10.4 L 27.8 16 L 21.6 21.6 L 21.6 18.4 L 10.4 18.4 L 10.4 21.6 Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.9" stroke-linejoin="round" stroke-linecap="round"/>
'''

    move_body = f'''
  <path d="M 16 3.8 L 20.6 8.8 L 17.9 8.8 L 17.9 14.1 L 23.2 14.1 L 23.2 11.4 L 28.2 16
           L 23.2 20.6 L 23.2 17.9 L 17.9 17.9 L 17.9 23.2 L 20.6 23.2 L 16 28.2
           L 11.4 23.2 L 14.1 23.2 L 14.1 17.9 L 8.8 17.9 L 8.8 20.6 L 3.8 16
           L 8.8 11.4 L 8.8 14.1 L 14.1 14.1 L 14.1 8.8 L 11.4 8.8 Z"
        fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.8" stroke-linejoin="round"/>
'''

    not_allowed = f'''
  <circle cx="16" cy="16" r="10.2" fill="url(#fill_g)" stroke="{stroke}" stroke-width="2.0"/>
  <circle cx="16" cy="16" r="6.2" fill="none" stroke="#FF5C77" stroke-width="2.1"/>
  <line x1="11.6" y1="11.6" x2="20.4" y2="20.4" stroke="#FF5C77" stroke-width="2.2" stroke-linecap="round"/>
'''

    help_body = small_arrow + f'''
  <circle cx="22.8" cy="23.2" r="6.2" fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.75"/>
  <path d="M 21.0 21.6 C 21.0 20.3, 21.9 19.6, 22.9 19.6 C 24.0 19.6, 24.7 20.3, 24.7 21.3 C 24.7 22.2, 23.9 22.6, 23.3 23.1 C 22.9 23.4, 22.8 23.7, 22.8 24.3"
        fill="none" stroke="{stroke}" stroke-width="1.6" stroke-linecap="round"/>
  <circle cx="22.8" cy="26.3" r="0.95" fill="{stroke}"/>
'''

    copy_body = small_arrow + f'''
  <circle cx="22.8" cy="23.2" r="6.2" fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.75"/>
  <path d="M 22.8 19.9 L 22.8 26.5 M 19.5 23.2 L 26.1 23.2"
        stroke="#4ADE80" stroke-width="2.0" stroke-linecap="round"/>
'''

    alias_body = small_arrow + f'''
  <circle cx="22.8" cy="23.2" r="6.2" fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.75"/>
  <path d="M 20.0 25.6 C 20.2 22.9, 21.9 21.6, 24.8 21.6 M 22.9 19.6 L 25.2 21.6 L 22.9 23.6"
        fill="none" stroke="{stroke}" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
'''

    ctx_body = small_arrow + f'''
  <rect x="16.8" y="17.8" width="11.6" height="10.8" rx="2.6" fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.75"/>
  <path d="M 19.4 21.0 L 25.8 21.0 M 19.4 23.2 L 25.8 23.2 M 19.4 25.4 L 24.0 25.4"
        stroke="{stroke}" stroke-width="1.4" stroke-linecap="round"/>
'''

    def zoom_body(is_in):
        plus = f'<line x1="13.5" y1="10.2" x2="13.5" y2="16.8" stroke="{stroke}" stroke-width="1.8" stroke-linecap="round"/>' if is_in else ''
        return f'''
  <line x1="19.8" y1="19.8" x2="26.8" y2="26.8" stroke="{stroke}" stroke-width="5.2" stroke-linecap="round"/>
  <line x1="19.8" y1="19.8" x2="26.8" y2="26.8" stroke="{fill}" stroke-width="2.6" stroke-linecap="round"/>
  <circle cx="13.5" cy="13.5" r="8.2" fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.95"/>
  <line x1="10.2" y1="13.5" x2="16.8" y2="13.5" stroke="{stroke}" stroke-width="1.8" stroke-linecap="round"/>
  {plus}
'''

    def wait_frame(angle_deg):
        return f'''
  <circle cx="16" cy="16" r="10.4" fill="url(#fill_g)" stroke="{stroke}" stroke-width="2.0"/>
  <circle cx="16" cy="16" r="6.2" fill="none" stroke="{stroke}" stroke-opacity="0.22" stroke-width="2.2"/>
  <g transform="rotate({angle_deg} 16 16)">
    <path d="M 16 9.8 A 6.2 6.2 0 0 1 22.2 16"
          fill="none" stroke="{stroke}" stroke-width="2.5" stroke-linecap="round"/>
  </g>
'''

    def progress_frame(angle_deg):
        return small_arrow + f'''
  <circle cx="22.8" cy="23.2" r="6.2" fill="url(#fill_g)" stroke="{stroke}" stroke-width="1.75"/>
  <circle cx="22.8" cy="23.2" r="3.6" fill="none" stroke="{stroke}" stroke-opacity="0.22" stroke-width="1.6"/>
  <g transform="rotate({angle_deg} 22.8 23.2)">
    <path d="M 22.8 19.6 A 3.6 3.6 0 0 1 26.4 23.2"
          fill="none" stroke="{stroke}" stroke-width="1.9" stroke-linecap="round"/>
  </g>
'''

    static = {
        "default":      (default_body,   6.8,  4.4,  ["left_ptr", "arrow", "top_left_arrow", "right_ptr"]),
        "pointer":      (pointer_body,   13.0, 4.2,  ["hand2", "hand1", "pointing_hand", "e29285e634086352946a0e7090d73106", "9d800788f1b08800ae810202380a0822"]),
        "text":         (text_body,      16.0, 16.0, ["xterm", "ibeam"]),
        "vertical-text":(f'<g transform="rotate(90 16 16)">{text_body}</g>', 16.0, 16.0, []),
        "crosshair":    (crosshair_body, 16.0, 16.0, ["cross", "tcross", "diamond_cross"]),
        "cell":         (cell_body,      16.0, 16.0, ["plus"]),
        "grab":         (grab_body,      16.0, 15.0, ["openhand", "hand", "5aca4d189052212118709018842178c0"]),
        "grabbing":     (grabbing_body,  16.0, 16.0, ["closedhand", "dnd-move", "dnd-none", "208530c400c041818281048008011002", "4498f0e0c1937ffe01fd06f973665830", "9081237383d90e509aa00f00170e968f"]),
        "move":         (move_body,      16.0, 16.0, ["fleur", "all-scroll", "size_all"]),
        "ew-resize":    (resize_h,       16.0, 16.0, ["sb_h_double_arrow", "h_double_arrow", "col-resize", "size_hor", "e-resize", "w-resize", "left_side", "right_side", "split_h", "028006030e0e7ebffc7f7070c0600140"]),
        "ns-resize":    (f'<g transform="rotate(90 16 16)">{resize_h}</g>',  16.0, 16.0, ["sb_v_double_arrow", "v_double_arrow", "row-resize", "size_ver", "n-resize", "s-resize", "top_side", "bottom_side", "split_v", "00008160000006810000408080010102"]),
        "nwse-resize":  (f'<g transform="rotate(45 16 16)">{resize_h}</g>',  16.0, 16.0, ["size_fdiag", "nw-resize", "se-resize", "top_left_corner", "bottom_right_corner", "bd_double_arrow", "c7088f0f3e6c8088236ef8e1e3e70000"]),
        "nesw-resize":  (f'<g transform="rotate(-45 16 16)">{resize_h}</g>', 16.0, 16.0, ["size_bdiag", "ne-resize", "sw-resize", "top_right_corner", "bottom_left_corner", "fd_double_arrow", "fcf1c3c7cd4491d801f1e1c78f100000"]),
        "not-allowed":  (not_allowed,    16.0, 16.0, ["crossed_circle", "no-drop", "forbidden", "pirate", "03b6e0fcb3499374a867c041f52298f0"]),
        "help":         (help_body,      5.2,  3.5,  ["question_arrow", "whats_this", "left_ptr_help", "d9ce0ab605698f320427677b458ad60b"]),
        "copy":         (copy_body,      5.2,  3.5,  ["dnd-copy", "1081e37283d90000800003c07f3ef6bf", "6407b0e94181790501fd1e167b474872"]),
        "alias":        (alias_body,     5.2,  3.5,  ["link", "dnd-link", "3085a0e285430894940527032f8b26df", "640fb0e74195791501fd1ed57b41487f"]),
        "context-menu": (ctx_body,       5.2,  3.5,  []),
        "zoom-in":      (zoom_body(True),  13.5, 13.5, []),
        "zoom-out":     (zoom_body(False), 13.5, 13.5, []),
    }
    anim = {
        "wait":     (wait_frame,     16.0, 16.0, ["watch"]),
        "progress": (progress_frame, 5.2,  3.5,  ["left_ptr_watch", "half-busy", "08e8e1c95fe2fc01f976f1e063a24ccd", "3ecb610c1bf2410f44200f48c40d3599", "00000000000000020006000e7e9ffc3f"]),
    }
    return static, anim


def render_argb_premul(svg_path, px):
    handle = Rsvg.Handle.new_from_file(svg_path)
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, px, px)
    ctx = cairo.Context(surf)
    rect = Rsvg.Rectangle()
    rect.x, rect.y, rect.width, rect.height = 0, 0, px, px
    handle.render_document(ctx, rect)
    return bytes(surf.get_data())


def write_xcursor(out_path, frames):
    MAGIC = b"Xcur"
    HEADER_SIZE = 16
    VERSION = 0x00010000
    NTOC = len(frames)
    IMAGE_TYPE = 0xFFFD0002
    CHUNK_HEADER_SIZE = 36
    toc_entries, chunks = [], []
    offset = HEADER_SIZE + NTOC * 12
    for nom, w, h, xh, yh, delay, pixels in frames:
        toc_entries.append(struct.pack("<III", IMAGE_TYPE, nom, offset))
        chunks.append(struct.pack("<IIIIIIIII", CHUNK_HEADER_SIZE, IMAGE_TYPE, nom, 1, w, h, xh, yh, delay) + pixels)
        offset += CHUNK_HEADER_SIZE + len(pixels)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<4sIII", MAGIC, HEADER_SIZE, VERSION, NTOC))
        for t in toc_entries:
            f.write(t)
        for c in chunks:
            f.write(c)


def build_hyprcursor_into(stroke, fill, theme_name):
    """Compile vector Hyprcursor theme into ~/.local/share/icons/<theme_name> (~24ms)."""
    if os.path.exists(HC_SRC):
        shutil.rmtree(HC_SRC)
    if os.path.exists(HC_OUT):
        shutil.rmtree(HC_OUT)
    os.makedirs(HC_SRC, exist_ok=True)
    os.makedirs(HC_OUT, exist_ok=True)

    static, anim = build_cursor_defs(stroke, fill)
    with open(os.path.join(HC_SRC, "manifest.hl"), "w") as f:
        f.write(f"name = {theme_name}\n")
        f.write("description = Dynamic rounded-triangle cursor theme\n")
        f.write("version = 2.0\n")
        f.write("cursors_directory = hyprcursors\n")

    hc_cur_root = os.path.join(HC_SRC, "hyprcursors")
    os.makedirs(hc_cur_root, exist_ok=True)

    for name, (body, hx, hy, aliases) in static.items():
        cdir = os.path.join(hc_cur_root, name)
        os.makedirs(cdir)
        with open(os.path.join(cdir, f"{name}.svg"), "w") as f:
            f.write(wrap_svg(body, stroke, fill))
        with open(os.path.join(cdir, "meta.hl"), "w") as f:
            f.write(f"resize_algorithm = none\nhotspot_x = {hx/32.0:.6f}\nhotspot_y = {hy/32.0:.6f}\n")
            for a in aliases:
                f.write(f"define_override = {a}\n")
            f.write(f"define_size = 0, {name}.svg\n")

    for name, (fn, hx, hy, aliases) in anim.items():
        cdir = os.path.join(hc_cur_root, name)
        os.makedirs(cdir)
        with open(os.path.join(cdir, "meta.hl"), "w") as f:
            f.write(f"resize_algorithm = none\nhotspot_x = {hx/32.0:.6f}\nhotspot_y = {hy/32.0:.6f}\n")
            for a in aliases:
                f.write(f"define_override = {a}\n")
            for i in range(12):
                fn_svg = f"{name}_{i:02d}.svg"
                with open(os.path.join(cdir, fn_svg), "w") as sf:
                    sf.write(wrap_svg(fn(i * 30), stroke, fill))
                f.write(f"define_size = 0, {fn_svg}, 60\n")

    subprocess.run([HYPRCURSOR_UTIL, "--create", HC_SRC, "-o", HC_OUT], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    built = os.path.join(HC_OUT, f"theme_{theme_name}")
    target = os.path.join(ICONS_DIR, theme_name)
    if os.path.exists(target):
        shutil.rmtree(target)
    shutil.move(built, target)
    return static, anim


def update_static_xcursor_theme(stroke, fill, static, anim):
    """Persist full dual Hyprcursor + XCursor package at ~/.local/share/icons/Lilzieus-Obsidian."""
    if os.path.exists(SVG_DIR):
        shutil.rmtree(SVG_DIR)
    os.makedirs(SVG_DIR, exist_ok=True)
    for name, (body, _, _, _) in static.items():
        with open(os.path.join(SVG_DIR, f"{name}.svg"), "w") as f:
            f.write(wrap_svg(body, stroke, fill))
    for name, (fn, _, _, _) in anim.items():
        for i in range(12):
            with open(os.path.join(SVG_DIR, f"{name}_{i:02d}.svg"), "w") as f:
                f.write(wrap_svg(fn(i * 30), stroke, fill))

    stage = INSTALL_DIR + ".new"
    if os.path.exists(stage):
        shutil.rmtree(stage)
    os.makedirs(os.path.join(stage, "cursors"), exist_ok=True)

    # Copy latest Hyprcursor files from the active slot
    slot = open(SLOT_FILE).read().strip() if os.path.exists(SLOT_FILE) else "A"
    slot_dir = os.path.join(ICONS_DIR, f"{BASE_NAME}-{slot}")
    if os.path.exists(slot_dir):
        for item in os.listdir(slot_dir):
            s, d = os.path.join(slot_dir, item), os.path.join(stage, item)
            if os.path.isdir(s):
                shutil.copytree(s, d)
            else:
                shutil.copy2(s, d)

    with open(os.path.join(stage, "index.theme"), "w") as f:
        f.write(f"[Icon Theme]\nName={BASE_NAME}\nComment=Dynamic rounded-triangle cursor theme\nInherits=Adwaita\n")

    SIZES = [16, 20, 24, 32, 48]
    xcur_dir = os.path.join(stage, "cursors")
    for name, (_, hx, hy, aliases) in static.items():
        svg_p = os.path.join(SVG_DIR, f"{name}.svg")
        frames = [(sz, sz, sz, max(0, min(sz-1, int(round(hx*sz/32.0)))), max(0, min(sz-1, int(round(hy*sz/32.0)))), 50, render_argb_premul(svg_p, sz)) for sz in SIZES]
        write_xcursor(os.path.join(xcur_dir, name), frames)
        for a in aliases:
            lp = os.path.join(xcur_dir, a)
            if not os.path.lexists(lp):
                os.symlink(name, lp)

    for name, (_, hx, hy, aliases) in anim.items():
        frames = []
        for sz in SIZES:
            xh = max(0, min(sz-1, int(round(hx*sz/32.0))))
            yh = max(0, min(sz-1, int(round(hy*sz/32.0))))
            for i in range(12):
                frames.append((sz, sz, sz, xh, yh, 60, render_argb_premul(os.path.join(SVG_DIR, f"{name}_{i:02d}.svg"), sz)))
        write_xcursor(os.path.join(xcur_dir, name), frames)
        for a in aliases:
            lp = os.path.join(xcur_dir, a)
            if not os.path.lexists(lp):
                os.symlink(name, lp)

    old = INSTALL_DIR + ".old"
    if os.path.exists(old):
        shutil.rmtree(old)
    if os.path.exists(INSTALL_DIR):
        os.rename(INSTALL_DIR, old)
    os.rename(stage, INSTALL_DIR)
    if os.path.exists(old):
        shutil.rmtree(old)


def main():
    force = "--force" in sys.argv
    new_stroke, new_fill = load_palette()
    new_sig = f"{new_stroke}|{new_fill}"

    old_stroke, old_fill = new_stroke, new_fill
    have_old = False
    if os.path.exists(STAMP_FILE):
        parts = open(STAMP_FILE).read().strip().split("|")
        if len(parts) == 2 and parts[0].startswith("#") and parts[1].startswith("#"):
            old_stroke, old_fill = parts[0], parts[1]
            have_old = True

    if not force and have_old and f"{old_stroke}|{old_fill}" == new_sig and os.path.exists(INSTALL_DIR):
        return

    slot = open(SLOT_FILE).read().strip() if os.path.exists(SLOT_FILE) else "B"
    if slot not in ("A", "B"):
        slot = "B"

    # Build smooth eased color crossfade steps if transitioning from a known previous color
    if have_old and (old_stroke != new_stroke or old_fill != new_fill):
        s0, s1 = hex_to_rgb(old_stroke), hex_to_rgb(new_stroke)
        f0, f1 = hex_to_rgb(old_fill), hex_to_rgb(new_fill)
        steps = 8
        step_ms = 0.042  # ~340ms silky-smooth total fade, zero Adwaita flash!
        last_static = last_anim = None
        for i in range(1, steps + 1):
            t0 = time.perf_counter()
            e = ease_out_cubic(i / steps)
            cs = rgb_to_hex(mix(s0, s1, e))
            cf = rgb_to_hex(mix(f0, f1, e))
            slot = "B" if slot == "A" else "A"
            tname = f"{BASE_NAME}-{slot}"
            last_static, last_anim = build_hyprcursor_into(cs, cf, tname)
            if os.path.exists(HYPRCTL):
                subprocess.run([HYPRCTL, "setcursor", tname, str(CURSOR_SIZE)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            with open(SLOT_FILE, "w") as sf:
                sf.write(slot)
            rem = step_ms - (time.perf_counter() - t0)
            if rem > 0 and i < steps:
                time.sleep(rem)
        static, anim = last_static, last_anim
    else:
        slot = "B" if slot == "A" else "A"
        tname = f"{BASE_NAME}-{slot}"
        static, anim = build_hyprcursor_into(new_stroke, new_fill, tname)
        if os.path.exists(HYPRCTL):
            subprocess.run([HYPRCTL, "setcursor", tname, str(CURSOR_SIZE)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        with open(SLOT_FILE, "w") as sf:
            sf.write(slot)

    # Save canonical full XCursor + Hyprcursor package for GTK/Qt/apps/reboots
    update_static_xcursor_theme(new_stroke, new_fill, static, anim)

    with open(STAMP_FILE, "w") as f:
        f.write(new_sig + "\n")

    print(f"cursor: smoothly faded to border={new_stroke} fill={new_fill} (slot {slot})")


if __name__ == "__main__":
    main()
