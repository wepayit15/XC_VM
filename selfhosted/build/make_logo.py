#!/usr/bin/env python3
"""Draws the XC_DM wordmark (1352x729, transparent) over the three logo PNGs.
Plain text in DejaVu Sans Bold: white letters, dark outline, orange underline."""
import sys, cairocffi as cairo
W, H = 1352, 729
s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
c = cairo.Context(s)
c.select_font_face('DejaVu Sans', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
c.set_font_size(300)
text = 'XC_DM'
xb, yb, tw, th, xa, ya = c.text_extents(text)
x, y = (W - tw) / 2 - xb, (H - th - 76) / 2 - yb
c.move_to(x, y); c.text_path(text)
c.set_line_join(cairo.LINE_JOIN_ROUND)
c.set_source_rgb(0.12, 0.05, 0.08); c.set_line_width(36); c.stroke_preserve()
c.set_source_rgb(1, 1, 1); c.fill()
# underline bar
c.rectangle((W - tw) / 2, y + yb + th + 30, tw, 46)
g = cairo.LinearGradient((W - tw) / 2, 0, (W + tw) / 2, 0)
g.add_color_stop_rgb(0, 1.0, 0.45, 0.1); g.add_color_stop_rgb(1, 1.0, 0.78, 0.15)
c.set_source(g); c.fill()
for out in sys.argv[1:]:
    s.write_to_png(out)
print('logo ok')
