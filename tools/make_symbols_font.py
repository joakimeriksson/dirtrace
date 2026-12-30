#!/usr/bin/env python3
"""The arrows and controller buttons the menus use, as a font of our own: a browser has no system
font to borrow them from.   uv run --with fonttools tools/make_symbols_font.py"""
import math, os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

W, MID, R = 900, 360, 330      # advance, height of the middle, half size
def at(x, y): return (round(W / 2 + x * R), round(MID + y * R))
def turn(points, quarter):
    for _ in range(quarter): points = [(y, -x) for x, y in points]     # clockwise
    return points
def inside(points, k): return [(x * k, y * k) for x, y in reversed(points)]
tri = [(-0.95, -0.8), (0, 0.9), (0.95, -0.8)]
arrow = [(-0.17, -0.95), (-0.17, 0.2), (-0.7, 0.2), (0, 0.95), (0.7, 0.2), (0.17, 0.2), (0.17, -0.95)]
square = [(-0.85, -0.85), (-0.85, 0.85), (0.85, 0.85), (0.85, -0.85)]
circle = [(0.95 * math.sin(a * math.pi / 24), 0.95 * math.cos(a * math.pi / 24)) for a in range(48)]
t, l = 0.17, 0.85
cross = [((x + y) * 0.7071, (y - x) * 0.7071) for x, y in
         [(-t, -l*1.2), (-t, -t), (-l*1.2, -t), (-l*1.2, t), (-t, t), (-t, l*1.2), (t, l*1.2), (t, t), (l*1.2, t), (l*1.2, -t), (t, -t), (t, -l*1.2)]]
hollow = [(-0.42, -0.47), (0, 0.29), (0.42, -0.47)]
shapes = {"▲": [tri], "▶": [turn(tri, 1)], "▼": [turn(tri, 2)], "◀": [turn(tri, 3)], "↑": [arrow], "→": [turn(arrow, 1)], "↓": [turn(arrow, 2)],
          "←": [turn(arrow, 3)], "✕": [cross], "○": [circle, inside(circle, 0.72)], "□": [square, inside(square, 0.7)], "△": [tri, list(reversed(hollow))]}
glyphs = {".notdef": TTGlyphPen(None).glyph()}
for ch, outlines in shapes.items():
    pen = TTGlyphPen(None)
    for o in outlines:
        pen.moveTo(at(*o[0]))
        for p in o[1:]: pen.lineTo(at(*p))
        pen.closePath()
    glyphs["uni%04X" % ord(ch)] = pen.glyph()
fb = FontBuilder(1000, isTTF=True)
fb.setupGlyphOrder(list(glyphs))
fb.setupCharacterMap({ord(c): "uni%04X" % ord(c) for c in shapes})
fb.setupGlyf(glyphs)
fb.setupHorizontalMetrics({g: (W, 0) for g in glyphs})
fb.setupHorizontalHeader(ascent=800, descent=-200)
fb.setupNameTable({"familyName": "Dirtrace Symbols", "styleName": "Regular"})
fb.setupOS2(sTypoAscender=800, usWinAscent=800, usWinDescent=200)
fb.setupPost()
fb.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fonts", "Symbols.ttf"))
