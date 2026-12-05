#!/usr/bin/env python3
import colorsys
import json
import math
import os
import sys
from PIL import Image

wall_path = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else ""
if not wall_path:
    state_wall = os.path.expanduser("~/.local/state/qs-wallpaper")
    if os.path.exists(state_wall):
        with open(state_wall) as f:
            wall_path = f.read().strip()

def hsv_hex(h, s, v):
    r, g, b = colorsys.hsv_to_rgb(h % 1.0, max(0.0, min(1.0, s)), max(0.0, min(1.0, v)))
    return "#{:02x}{:02x}{:02x}".format(int(round(r * 255)), int(round(g * 255)), int(round(b * 255)))

def lum(hx):
    hx = hx.lstrip("#")
    r, g, b = int(hx[0:2], 16) / 255.0, int(hx[2:4], 16) / 255.0, int(hx[4:6], 16) / 255.0
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def hue_dist(h1, h2):
    d = abs(h1 - h2)
    return min(d, 1.0 - d)

h_main, s_main, v_main = 0.58, 0.45, 0.85
h_warm, s_warm = 0.08, 0.50

if wall_path and os.path.exists(wall_path):
    try:
        img = Image.open(wall_path).convert("RGB")
        img.thumbnail((96, 96), Image.Resampling.LANCZOS)
        q = img.quantize(colors=24, method=Image.Quantize.MEDIANCUT).convert("RGB")
        counts = q.getcolors(maxcolors=24) or []
        cands = []
        for cnt, (r, g, b) in counts:
            h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
            if v < 0.08 or v > 0.96:
                continue
            score = (s ** 1.35) * (0.35 + 0.65 * (1.0 - abs(v - 0.62))) * math.sqrt(cnt)
            cands.append((score, cnt, h, s, v))
        cands.sort(reverse=True)
        if cands:
            _, _, h_main, s_main, v_main = cands[0]
            for _, _, h2, s2, _ in cands[1:]:
                if hue_dist(h_main, h2) > 0.09 and s2 > 0.22:
                    h_warm, s_warm = h2, s2
                    break
            else:
                h_warm = (h_main + 0.12) % 1.0
                s_warm = max(0.35, min(0.75, s_main))
    except Exception:
        pass

acc_s = max(0.30, min(0.72, s_main if s_main > 0.15 else 0.35))
acc_v = 0.86 if s_main > 0.15 else 0.82
warm_s = max(0.32, min(0.72, s_warm))
warm_v = 0.86

bg_s = min(0.24, max(0.08, acc_s * 0.35))
accent = hsv_hex(h_main, acc_s, acc_v)
accent_warm = hsv_hex(h_warm, warm_s, warm_v)
accent_on = "#141618" if lum(accent) > 0.42 else "#f2f4f6"

bg_frame = hsv_hex(h_main, bg_s, 0.12)
bg_surface = hsv_hex(h_main, bg_s, 0.16)
bg_pill = hsv_hex(h_main, bg_s, 0.20)
bg_pill_hover = hsv_hex(h_main, bg_s, 0.26)
bg_elevated = hsv_hex(h_main, bg_s, 0.23)
fg = hsv_hex(h_main, min(0.10, bg_s * 0.4), 0.90)
fg_muted = hsv_hex(h_main, min(0.12, bg_s * 0.5), 0.62)
fg_dim = hsv_hex(h_main, min(0.12, bg_s * 0.5), 0.44)
border_subtle = hsv_hex(h_main, bg_s * 0.9, 0.32)

palette = {
    "folder": "Adaptive",
    "bgFrame": bg_frame,
    "bgSurface": bg_surface,
    "bgPill": bg_pill,
    "bgPillHover": bg_pill_hover,
    "bgElevated": bg_elevated,
    "fg": fg,
    "fgMuted": fg_muted,
    "fgDim": fg_dim,
    "accent": accent,
    "accentWarm": accent_warm,
    "accentOn": accent_on,
    "borderSubtle": border_subtle,
    "danger": "#e67e80",
    "hyprActive": accent.lstrip("#"),
    "hyprInactive": border_subtle.lstrip("#"),
    "gtkTheme": "Adaptive",
}

out_file = os.path.expanduser("~/.local/state/qs-adaptive-palette.json")
os.makedirs(os.path.dirname(out_file), exist_ok=True)
with open(out_file, "w") as f:
    json.dump(palette, f)

gtk_css = "\n".join([
    f"@define-color accent_bg_color {accent};",
    f"@define-color accent_fg_color {accent_on};",
    f"@define-color accent_color {accent};",
    f"@define-color window_bg_color {bg_frame};",
    f"@define-color window_fg_color {fg};",
    f"@define-color view_bg_color {bg_surface};",
    f"@define-color view_fg_color {fg};",
    f"@define-color headerbar_bg_color {bg_frame};",
    f"@define-color headerbar_fg_color {fg};",
    f"@define-color headerbar_backdrop_color {bg_frame};",
    f"@define-color card_bg_color {bg_pill};",
    f"@define-color card_fg_color {fg};",
    f"@define-color popover_bg_color {bg_elevated};",
    f"@define-color popover_fg_color {fg};",
    f"@define-color dialog_bg_color {bg_surface};",
    f"@define-color dialog_fg_color {fg};",
    f"@define-color sidebar_bg_color {bg_frame};",
    f"@define-color sidebar_fg_color {fg};",
    f"@define-color sidebar_backdrop_color {bg_frame};",
    f"@define-color theme_selected_bg_color {accent};",
    f"@define-color theme_selected_fg_color {accent_on};",
]) + "\n"
with open(os.path.expanduser("~/.local/state/qs-adaptive-gtk.css"), "w") as f:
    f.write(gtk_css)

kitty_dir = os.path.expanduser("~/.config/kitty/themes")
os.makedirs(kitty_dir, exist_ok=True)
kitty_conf = "\n".join([
    f"background {bg_frame}",
    f"foreground {fg}",
    f"cursor {accent}",
    f"cursor_text_color {accent_on}",
    f"selection_background {bg_pill_hover}",
    f"selection_foreground {fg}",
    f"active_tab_background {accent}",
    f"active_tab_foreground {accent_on}",
    f"inactive_tab_background {bg_surface}",
    f"inactive_tab_foreground {fg_muted}",
    f"color0 {bg_surface}",
    f"color8 {border_subtle}",
    "color1 #e67e80",
    "color9 #e67e80",
    f"color2 {accent}",
    f"color10 {accent}",
    f"color3 {accent_warm}",
    f"color11 {accent_warm}",
    f"color4 {accent}",
    f"color12 {accent}",
    f"color5 {accent_warm}",
    f"color13 {accent_warm}",
    f"color6 {accent}",
    f"color14 {accent}",
    f"color7 {fg}",
    f"color15 {fg}",
]) + "\n"
with open(os.path.join(kitty_dir, "adaptive.conf"), "w") as f:
    f.write(kitty_conf)

print(json.dumps(palette))
