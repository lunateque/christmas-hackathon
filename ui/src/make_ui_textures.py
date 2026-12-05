"""Draws every UI texture in ui/textures/ as pixel art. No generated images: everything is painted here in code.

Run:  tools/.venv/bin/python ui/src/make_ui_textures.py

1 art pixel = 2x2 texels = 2 canvas units = 1 pixel of the UI's internal 640x360 render (see ui_style.gd: the HUD
and the shop are drawn into a half-resolution SubViewport and upscaled with nearest, like the 3D world).
Every texture is snapped to the shared palette with tools/postprocess.py's to_palette() (the step-3 pass; the
sprite crop/resize is skipped so nine-patch borders stay exact). Nine-patch margins used in Godot are noted per file
in texels (= 2 x art pixels).
"""
import os
import random
import sys
from PIL import Image

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from postprocess import load_palette, to_palette  # noqa: E402  the shared step-3 palette pass

PAL = load_palette()
OUT = os.path.join(os.path.dirname(__file__), "..", "textures")
SCALE = 2


def hx(s):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), 255)


T = (0, 0, 0, 0)
INK = hx("17131c")
PL0 = hx("17131c")
PL1 = hx("241c2b")
PL2 = hx("33283a")
PL3 = hx("46384a")
W0 = hx("3b2418")
W1 = hx("55331f")
W2 = hx("6f4528")
W3 = hx("8c5a33")
W4 = hx("a87444")
R0 = hx("4a1018")
R1 = hx("6e1620")
R2 = hx("8f1f29")
R3 = hx("b02a31")
R4 = hx("cf4a44")
B0 = hx("6b4a14")
B1 = hx("96691c")
B2 = hx("c08a26")
B3 = hx("dca93a")
B4 = hx("f0c85a")
B5 = hx("f8e09a")
CR = hx("f6e6cf")
CR1 = hx("edcfb0")
SK = hx("b98a70")
SK1 = hx("d9ae8e")
SN = hx("cfd6f0")
SN1 = hx("eef1fb")
SN0 = hx("a9b3dc")


class Pix:
    def __init__(self, w, h, fill=T):
        self.im = Image.new("RGBA", (w, h), fill)
        self.w, self.h = w, h

    def p(self, x, y, c):
        if c is not None and 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((x, y), c)

    def get(self, x, y):
        return self.im.getpixel((x, y))

    def rect(self, x0, y0, x1, y1, c):  # inclusive
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.p(x, y, c)

    def hline(self, x0, x1, y, c):
        self.rect(x0, y, x1, y, c)

    def vline(self, x, y0, y1, c):
        self.rect(x, y0, x, y1, c)

    def ring(self, i, top, left, bottom, right, cut=0):
        """One rectangular ring i pixels in from the edge, lit top/left, shaded bottom/right."""
        w, h = self.w, self.h
        self.hline(i + cut, w - 1 - i - cut, i, top)
        self.vline(i, i + cut, h - 1 - i - cut, left)
        self.hline(i + cut, w - 1 - i - cut, h - 1 - i, bottom)
        self.vline(w - 1 - i, i + cut, h - 1 - i - cut, right)

    def rows(self, x0, y0, rows, pal):
        for y, line in enumerate(rows):
            for x, ch in enumerate(line):
                if ch in pal:
                    self.p(x0 + x, y0 + y, pal[ch])

    def clear_corners(self):
        for (x, y) in ((0, 0), (self.w - 1, 0), (0, self.h - 1), (self.w - 1, self.h - 1)):
            self.p(x, y, T)

    def save(self, name):
        out = to_palette(self.im, PAL).resize((self.w * SCALE, self.h * SCALE), Image.NEAREST)
        out.save(os.path.join(OUT, name + ".png"))


def grain(px, x0, y0, x1, y1, base, dark, light, seed, density=0.12, period=None):
    """Horizontal wood grain streaks. With period, the pattern repeats every `period` pixels (for tiled edges)."""
    rnd = random.Random(seed)
    px.rect(x0, y0, x1, y1, base)
    for y in range(y0, y1 + 1):
        streaks = []
        x = 0
        span = period or (x1 - x0 + 1)
        while x < span:
            if rnd.random() < density:
                ln = rnd.randint(2, 7)
                streaks.append((x, ln, dark if rnd.random() < 0.7 else light))
                x += ln
            x += 1
        for xs in range(x0, x1 + 1, span):
            for (sx, ln, c) in streaks:
                for i in range(ln):
                    if xs + sx + i <= x1:
                        px.p(xs + sx + i, y, c)


RIVET = [".a.", "abc", ".c."]


def rivet(px, x, y):
    px.rows(x, y, RIVET, {"a": B4, "b": B3, "c": B1})
    px.p(x + 1, y, B5)


def corner_plate(px, x, y, fx, fy):
    """Brass L-shaped corner bracket, 7x7, with a rivet. fx/fy = +1/-1 mirror."""
    shape = [
        "XXXXXXX",
        "X5444XX",
        "X4332X.",
        "X432X..",
        "X42X...",
        "XXX....",
        "X......",
    ]
    for j, line in enumerate(shape):
        for i, ch in enumerate(line):
            c = {"X": INK, "5": B5, "4": B4, "3": B3, "2": B2}.get(ch)
            if c:
                xx = x + (i if fx > 0 else -i)
                yy = y + (j if fy > 0 else -j)
                if fx < 0 and ch == "5":
                    c = B3
                if fy < 0 and ch in "54":
                    c = B2
                px.p(xx, yy, c)
    rx = x + (2 if fx > 0 else -4)
    ry = y + (2 if fy > 0 else -4)
    rivet(px, rx, ry)


# ---------------------------------------------------------------- big panel: carved wood + brass
def panel():
    # 48x48 art; nine-patch margin 13 art = 26 texels; edges tile every 22 art px (rivet in the middle)
    S = 48
    px = Pix(S, S)
    grain(px, 0, 0, S - 1, S - 1, PL1, PL0, PL2, 3, 0.05)
    # outer ink with cut corners
    px.ring(0, INK, INK, INK, INK, cut=1)
    # carved wood band, 4 px
    for i in range(1, 5):
        px.ring(i, W2, W2, W1, W1)
    grain(px, 2, 2, S - 3, 3, W2, W1, W3, 11, 0.25, period=22)
    grain(px, 2, S - 4, S - 3, S - 3, W1, W0, W2, 12, 0.25, period=22)
    for y in range(2, S - 2):  # vertical band grain
        for x in (2, 3):
            if random.Random(y * 7 + x).random() < 0.25:
                px.p(x, y, W1)
        for x in (S - 4, S - 3):
            if random.Random(y * 13 + x).random() < 0.25:
                px.p(x, y, W0)
    px.ring(1, W4, W3, W0, W0)   # bevel: lit top-left edge
    px.ring(4, W0, W0, W3, W3)   # inner bevel of the band (recessed)
    # brass trim line + ink
    px.ring(5, B3, B3, B1, B1)
    px.ring(6, INK, INK, INK, INK)
    # inner shadow on the fill
    px.hline(7, S - 8, 7, PL0); px.vline(7, 7, S - 8, PL0)
    px.hline(8, S - 9, 8, PL0)
    px.vline(8, 8, S - 9, PL0)
    # thin inner hairline
    px.ring(10, B0, B0, B0, B0, cut=1)
    # corner brass brackets
    corner_plate(px, 1, 1, 1, 1)
    corner_plate(px, S - 2, 1, -1, 1)
    corner_plate(px, 1, S - 2, 1, -1)
    corner_plate(px, S - 2, S - 2, -1, -1)
    # edge rivets (in the tiled middle segment: x/y = 24)
    m = S // 2 - 1
    for (x, y) in ((m, 1), (m, S - 4), (1, m), (S - 4, m)):
        rivet(px, x, y)
    px.clear_corners()
    px.save("panel")


def plaque():
    # shop sign: wood board with a brass frame and brackets, 48x32 art; margin 12 art (24 texels)
    W, H = 48, 32
    px = Pix(W, H)
    grain(px, 0, 0, W - 1, H - 1, W2, W1, W3, 7, 0.22)
    px.ring(0, INK, INK, INK, INK, cut=1)
    px.ring(1, B4, B4, B1, B1)
    px.ring(2, B3, B2, B1, B1)
    px.ring(3, INK, INK, INK, INK)
    px.ring(4, W0, W0, W3, W3)  # inner shadow / carved recess
    px.hline(5, W - 6, 5, W1)
    corner_plate(px, 1, 1, 1, 1)
    corner_plate(px, W - 2, 1, -1, 1)
    corner_plate(px, 1, H - 2, 1, -1)
    corner_plate(px, W - 2, H - 2, -1, -1)
    px.clear_corners()
    px.save("plaque")


def gear():
    # ornament on top of the shop sign, 19x19 art
    import math
    px = Pix(19, 19)
    c = 9.0
    for y in range(19):
        for x in range(19):
            dx, dy = x - c, y - c
            r = math.hypot(dx, dy)
            a = math.atan2(dy, dx)
            tooth = (math.cos(a * 8) > 0.2)
            outer = 8.6 if tooth else 6.8
            if r <= outer:
                if r > outer - 1.0:
                    col = INK
                elif r < 2.2:
                    col = INK
                elif r < 3.4:
                    col = B2
                elif r < 4.3:
                    col = B1
                else:
                    col = B4 if (dy < -1 and dx < 2) else (B3 if dy < 2 else B2)
                px.p(x, y, col)
    px.save("gear")


def row(name, fill, edge_hi, edge_lo, inner=None, glow=None, accent=None):
    # list row, 20x20 art, margin 6 art (12 texels)
    S = 20
    px = Pix(S, S)
    px.rect(0, 0, S - 1, S - 1, fill)
    px.ring(0, INK, INK, INK, INK, cut=1)
    px.ring(1, edge_hi, edge_hi, edge_lo, edge_lo)
    if inner:
        px.ring(2, inner, inner, inner, inner)
    # inner shadow under the top edge
    y = 3 if inner else 2
    px.hline(y, S - 1 - y, y, PL0)
    px.vline(y, y, S - 1 - y, PL0)
    if glow:
        px.ring(3, glow, glow, glow, glow)
    if accent:
        for (x, yy) in ((2, 2), (S - 3, 2), (2, S - 3), (S - 3, S - 3)):
            px.p(x, yy, accent)
    px.clear_corners()
    px.save(name)


def tab(name, fill, fill_hi, fill_lo, edge, edge_lo, glow=None):
    # tab, 20x20 art, margin 6 art; top lit, rivets in the corners
    S = 20
    px = Pix(S, S)
    px.rect(1, 1, S - 2, S - 2, fill)
    px.rect(3, 3, S - 4, 5, fill_hi)
    px.rect(3, S - 6, S - 4, S - 4, fill_lo)
    px.ring(0, INK, INK, INK, INK, cut=1)
    px.ring(1, edge, edge, edge_lo, edge_lo)
    px.ring(2, INK, INK, INK, INK)
    if glow:
        px.ring(3, glow, glow, glow, glow)
    for (x, y) in ((1, 1), (S - 2, 1), (1, S - 2), (S - 2, S - 2)):
        px.p(x, y, B5 if y == 1 else B2)
    px.save(name)


def button(name, fill, fill_hi, fill_lo, edge, edge_lo):
    # big button, 24x20 art, margin 7 art (14 texels); brass frame with corner rivets, bevelled face
    W, H = 24, 20
    px = Pix(W, H)
    px.rect(0, 0, W - 1, H - 1, fill)
    px.rect(4, 4, W - 5, 6, fill_hi)
    px.rect(4, H - 7, W - 5, H - 5, fill_lo)
    px.ring(0, INK, INK, INK, INK, cut=1)
    px.ring(1, edge, edge, edge_lo, edge_lo)
    px.ring(2, B2 if edge != W3 else W2, B2 if edge != W3 else W2, B0 if edge != W3 else W1, B0 if edge != W3 else W1)
    px.ring(3, INK, INK, INK, INK)
    px.hline(4, W - 5, 4, fill_hi)
    for (x, y) in ((1, 1), (W - 4, 1), (1, H - 4), (W - 4, H - 4)):
        if edge != W3:
            rivet(px, x, y)
    px.clear_corners()
    px.save(name)


def plate():
    # acorn counter: brass plate with pointed ends, 40x24 art; margins l/r 11 art, t/b 8 art
    W, H = 40, 24
    px = Pix(W, H)
    mid = (H - 1) / 2.0
    for y in range(H):
        d = abs(y - mid)
        cut = int(max(0.0, d - 4.0))
        x0, x1 = cut, W - 1 - cut
        for x in range(x0, x1 + 1):
            px.p(x, y, PL1 if y > mid else PL2)

    def inside(x, y, inset):
        d = abs(y - mid)
        cut = int(max(0.0, d - 4.0))
        return cut + inset <= x <= W - 1 - cut - inset and inset <= y <= H - 1 - inset

    for y in range(H):
        for x in range(W):
            if not inside(x, y, 0):
                continue
            if not inside(x, y, 1):
                c = INK
            elif not inside(x, y, 2):
                c = B5 if y < mid - 1 else (B3 if y < mid + 2 else B1)
                if x > W / 2 and y < mid - 1:
                    c = B4
            elif not inside(x, y, 3):
                c = B3 if y < mid else B1
            elif not inside(x, y, 4):
                c = B1 if y < mid else B0
            elif not inside(x, y, 5):
                c = INK
            elif not inside(x, y, 6):
                c = PL0 if y < mid + 3 else PL2   # inner shadow top, lit lip bottom
            else:
                continue
            px.p(x, y, c)
    # rivets on the points and on the long edges
    for (x, y) in ((2, int(mid) - 1), (W - 5, int(mid) - 1)):
        rivet(px, x, y)
    px.save("plate")


# ---------------------------------------------------------------- key caps and mouse glyphs
def keycap():
    # 14x15 art; margins: left/right 5 art, top 5, bottom 7 (texels x2). Cream key with a darker lip.
    W, H = 14, 15
    px = Pix(W, H)
    px.rect(1, 0, W - 2, H - 1, INK); px.rect(0, 1, W - 1, H - 2, INK)
    px.rect(1, 1, W - 2, H - 2, SK)
    px.rect(2, 1, W - 3, H - 5, CR)
    px.hline(2, W - 3, 1, (255, 252, 245, 255))
    px.vline(1, 2, H - 5, CR1)
    px.vline(W - 2, 2, H - 5, SK1)
    px.hline(2, W - 3, H - 4, CR1)
    px.hline(1, W - 2, H - 2, hx("8a6250"))
    px.save("keycap")


def mouse(name, which):
    # 13x17 art mouse, the pressed button in brass
    shape = [
        "...XXXXXXX...",
        "..XLLLXRRRX..",
        ".XLLLLXRRRRX.",
        "XLLLLLXRRRRRX",
        "XLLLLLXRRRRRX",
        "XLLLLLXRRRRRX",
        "XLLLLLXRRRRRX",
        "XXXXXXXXXXXXX",
        "XBBBBBBBBBBBX",
        "XBBBBBBBBBBBX",
        "XBBBBBBBBBBBX",
        "XBBBBBBBBBBBX",
        "XSBBBBBBBBBSX",
        ".XSSSSSSSSSX.",
        "..XSSSSSSSX..",
        "...XXXXXXX...",
        ".............",
    ]
    px = Pix(13, 17)
    for y, line in enumerate(shape):
        for x, ch in enumerate(line):
            c = {".": None, "X": INK, "B": CR, "S": SK}.get(ch)
            if ch == "L":
                c = (B4 if y < 3 else B3) if which == "l" else (CR if y > 1 else hx("fffcf5"))
            if ch == "R":
                c = (B4 if y < 3 else B3) if which == "r" else (CR if y > 1 else hx("fffcf5"))
            px.p(x, y, c)
    if which == "m":
        px.rect(6, 2, 6, 5, B3)
    px.save(name)


def arrow():
    px = Pix(7, 6)
    px.rows(0, 0, ["...X...", "..XXX..", ".XXXXX.", "XXXXXXX", "..XXX..", "..XXX.."], {"X": W0})
    px.save("key_arrow")


# ---------------------------------------------------------------- icons
PAL_ICON = {"X": INK, "0": B0, "1": B1, "2": B2, "3": B3, "4": B4, "5": B5, "c": CR, "s": SK, "w": W2,
            "W": W3, "d": W0, "D": W1, "r": R2, "R": R3, "n": SN, "N": SN1, "m": SN0, "g": PL3}


def icon(name, rows):
    px = Pix(max(len(r) for r in rows), len(rows))
    px.rows(0, 0, rows, PAL_ICON)
    px.save(name)


def icons():
    icon("tab_tools", [         # shovel, 16x16
        "...........XXX..",
        "..........X454X.",
        "..........X3X3X.",
        "...........XWX..",
        "..........XWdX..",
        ".........XWdX...",
        "........XWdX....",
        ".......XWdX.....",
        "..XXXXXWdX......",
        ".XnNNNXdX.......",
        "XnNNNnnX........",
        "XnNNnnmX........",
        "XnNnnmmX........",
        "XnnnmmX.........",
        ".XmmmX..........",
        "..XXX...........",
    ])
    icon("tab_transport", [     # sled with snow, 16x14
        "................",
        "....XXXXXXX.....",
        "...XNNNNNNNX....",
        "..XnNNNNNNnnX...",
        ".XXXXXXXXXXXXX..",
        ".XWWWWWWWWWWWX..",
        ".XwwwwwwwwwwwX.X",
        ".XdddddddddddXX3",
        "..X.X.....X.X.X3",
        "..X1X.....X1X.X3",
        "XX3XXXXXXXX3XX3X",
        "X4333333333333X.",
        ".X22222222222X..",
        "..XXXXXXXXXXX...",
    ])
    icon("tab_upgrades", [      # gear with an up arrow, 16x16
        "......XXXX......",
        "...XX.X44X.XX...",
        "..X44XX43XX43X..",
        "..X4433333332X..",
        "...X33XXXX32X...",
        ".XXX3XrRRrX3XXX.",
        "X4433XRRRRX3322X",
        "X433XRRRRRRX322X",
        "X333XXXrrXXX322X",
        ".XX3X.XrrX.X3XX.",
        "...X32XrrX32X...",
        "..X3322XX2221X..",
        "..X22X2222X21X..",
        "...XX.X21X.XX...",
        "......XXXX......",
        "................",
    ])
    icon("stat_volume", [       # shovel with a heap of snow
        "..........XXX",
        ".........X44X",
        "........X3WX.",
        ".......XWdX..",
        "......XWdX...",
        "..XXXXWdX....",
        ".XNNNXdX.....",
        "XnNNnnX......",
        "XnNnnmX......",
        "XnnmmX.......",
        ".XmmX........",
        "..XX.........",
    ])
    icon("stat_speed", [        # gauge
        "...XXXXXXX...",
        "..X4444443X..",
        ".X44.c.c.43X.",
        "X44.......32X",
        "X4c....X..c2X",
        "X4.....X...2X",
        "X3c...X....2X",
        "X3....X....2X",
        "X32..X44X..1X",
        ".X2..XXXX.21X",
        "..XXXXXXXXXX.",
    ])
    icon("stat_capacity", [     # bucket heaped with snow
        "...XXXXXXX...",
        "..XNNNNNNnX..",
        ".XNNNNNnnnmX.",
        "X44333333332X",
        ".XWWWWWWWWdX.",
        ".XwwwwwwwwdX.",
        ".X333333322X.",
        "..XwwwwwwdX..",
        "..XwwwwwwdX..",
        "..X3333221X..",
        "...XXXXXXX...",
    ])
    icon("stat_wind", [         # wind-up key
        ".XXX...XXX.",
        "X454X.X454X",
        "X4c3XX43c3X",
        "X333233233X",
        ".XX333333XX",
        "...X332X...",
        "....X3X....",
        "....X3X....",
        "...XX3XX...",
        "...X333X...",
        "...X3X3X...",
        "...XXXXX...",
    ])
    icon("placeholder", [       # neutral item placeholder until the 3D-render icons exist: a small crate
        "..XXXXXXXXXXXX..",
        ".XWWWWWWWWWWWWX.",
        "XW1111111111111X"[:16],
        "XwdwwwwwwwwwwdwX",
        "XwwdwwwwwwwwdwwX",
        "XwwwdwwwwwwdwwwX",
        "XwwwwdwwwwdwwwwX",
        "XwwwwwdwwdwwwwwX",
        "XwwwwwwddwwwwwwX",
        "XwwwwwdwwdwwwwwX",
        "XwwwwdwwwwdwwwwX",
        "XwwwdwwwwwwdwwwX",
        "XwwdwwwwwwwwdwwX",
        "XwdwwwwwwwwwwdwX",
        "X11111111111111X",
        ".XXXXXXXXXXXXXX.",
    ])
    icon("diamond", [".X.", "X3X", ".X."])
    icon("marker_arrow", [
        "XXXXXXXXX",
        "X5444443X",
        ".X44433X.",
        "..X433X..",
        "...X3X...",
        "....X....",
    ])


def acorn_fix():
    # the acorn rim uses ' ' which is not in the palette map: redraw with B1 there
    rows = [
        "......X......",
        ".....XwX.....",
        "...XXXXXXX...",
        "..XDWDWDWDX..",
        ".XDWDWDWDWDX.",
        ".XdDdDdDdDdX.",
        ".XXXXXXXXXXX.",
        ".X544333321X.",
        ".X443333321X.",
        ".X433333221X.",
        "..X3333221X..",
        "..X3332211X..",
        "...X322110X..",
        "....X2110X...",
        ".....XXXX....",
    ]
    icon("acorn", rows)


def marker_ring():
    # round world marker, 26x26 art: dark disc, bevelled brass ring with four rivets
    import math
    S = 26
    px = Pix(S, S)
    c = (S - 1) / 2.0
    for y in range(S):
        for x in range(S):
            d = math.hypot(x - c, y - c)
            if d > c + 0.5:
                continue
            if d > c - 0.5:
                col = INK
            elif d > c - 1.5:
                col = B4 if y < c - 3 else (B3 if y < c + 3 else B1)
            elif d > c - 2.5:
                col = B2 if y < c else B0
            elif d > c - 3.5:
                col = INK
            else:
                col = PL1 if y > c - 6 else PL0
            px.p(x, y, col)
    for (x, y) in ((11, 0), (11, S - 3), (0, 11), (S - 3, 11)):
        rivet(px, x, y)
    px.save("marker_ring")


def slot():
    # recessed icon slot inside rows, 14x14 art, margin 4 art
    px = Pix(14, 14)
    px.rect(0, 0, 13, 13, PL0)
    px.rect(2, 2, 11, 11, PL1)
    px.hline(0, 13, 0, INK); px.vline(0, 0, 13, INK)
    px.hline(1, 12, 1, PL0); px.vline(1, 1, 12, PL0)
    px.hline(1, 13, 13, W1); px.vline(13, 1, 13, W1)
    px.save("slot")


# ---------------------------------------------------------------- tutorial note: pinned paper, wax seal
def note():
    # paper card, 40x30 art; nine-patch margin 8 art (16 texels); the top-right corner is dog-eared
    W, H = 40, 30
    px = Pix(W, H)
    rnd = random.Random(21)
    px.rect(0, 0, W - 1, H - 1, CR)
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            r = rnd.random()
            if r < 0.05:
                px.p(x, y, CR1)
            elif r < 0.058:
                px.p(x, y, SK1)
    px.ring(1, CR, CR, CR1, CR1)
    px.ring(2, CR, CR, CR1, CR1)
    px.hline(2, W - 3, H - 3, SK1)        # paper thickness at the bottom
    px.ring(0, INK, INK, INK, INK, cut=1)
    px.hline(1, W - 2, H - 2, SK)
    px.vline(W - 2, 1, H - 2, SK1)
    px.clear_corners()
    # dog-ear: the corner folds over, its back side shows a shade darker
    f = 6
    x0 = W - 1 - f
    for y in range(0, f + 1):          # the corner above the diagonal is gone
        for x in range(x0 + y, W):
            px.p(x, y, T)
    for y in range(1, f + 1):          # the flap folded down onto the paper
        for x in range(x0, x0 + y):
            px.p(x, y, SK1 if (x - x0) >= y - 2 else CR1)
    for i in range(f + 1):             # ink along the fold and the flap's edges
        px.p(x0 + i, i, INK)
    px.vline(x0, 0, f, INK)
    px.hline(x0, W - 1, f, INK)
    px.save("note")


def pin():
    # brass thumbtack, 9x9 art
    px = Pix(9, 9)
    px.rows(0, 0, [
        "..XXXX...",
        ".X5443X..",
        "X544332X.",
        "X443321X.",
        "X433211X.",
        ".X3211Xs.",
        "..XXXXss.",
        "...sss...",
        ".........",
    ], {"X": INK, "5": B5, "4": B4, "3": B3, "2": B2, "1": B1, "s": PL2})
    px.save("pin")


def seal():
    # red wax seal with a cream tick, 17x17 art
    import math
    S = 17
    px = Pix(S, S)
    c = (S - 1) / 2.0
    for y in range(S):
        for x in range(S):
            a = math.atan2(y - c, x - c)
            r = c - 0.3 + 0.7 * math.sin(a * 7.0)      # blobby wax edge
            d = math.hypot(x - c, y - c)
            if d > r + 0.4:
                continue
            if d > r - 0.6:
                col = INK
            elif d > r - 1.6:
                col = R3 if y < c - 1 else (R2 if y < c + 2 else R1)
            elif d > 4.6 and d < 5.6:
                col = R1                                # pressed ring
            else:
                col = R2 if y > c - 2 else R3
            px.p(x, y, col)
    px.p(5, 4, R4); px.p(6, 3, R4); px.p(4, 5, R4)
    for (x, y) in ((5, 8), (6, 9), (7, 10), (8, 9), (9, 8), (10, 7), (11, 6)):
        px.p(x, y, CR); px.p(x, y + 1, CR1)
    px.save("seal")


def clock():
    # HUD clock dial, 23x23 art: bevelled brass ring like the marker, cream face, hour ticks (hands drawn in hud.gd)
    import math
    S = 23
    px = Pix(S, S)
    c = (S - 1) / 2.0
    for y in range(S):
        for x in range(S):
            d = math.hypot(x - c, y - c)
            if d > c + 0.5:
                continue
            if d > c - 0.5:
                col = INK
            elif d > c - 1.5:
                col = B4 if y < c - 3 else (B3 if y < c + 3 else B1)
            elif d > c - 2.5:
                col = B2 if y < c else B0
            elif d > c - 3.3:
                col = INK
            else:
                col = CR if (x + y) % 7 else CR1
            px.p(x, y, col)
    for k in range(12):
        a = k * math.pi / 6
        r = c - 4.6
        x, y = round(c + math.sin(a) * r), round(c - math.cos(a) * r)
        px.p(x, y, R3 if k % 3 == 0 else W1)
    px.save("clock")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    note()
    pin()
    seal()
    panel()
    plaque()
    gear()
    row("row", PL1, W2, W0)
    row("row_hover", PL2, W3, W1, accent=W3)
    row("row_sel", hx("3a2524"), B4, B2, inner=B1, accent=B5)
    tab("tab", PL1, PL2, PL0, W2, W0)
    tab("tab_sel", R1, R2, R0, B4, B2)
    button("button", R2, R3, R1, B4, B2)
    button("button_hover", R3, R4, R2, B5, B3)
    button("button_off", PL1, PL2, PL0, W3, W1)
    plate()
    keycap()
    mouse("mouse_l", "l")
    mouse("mouse_r", "r")
    mouse("mouse_m", "m")
    mouse("mouse", "none")
    arrow()
    icons()
    acorn_fix()
    marker_ring()
    slot()
    clock()
    print("ok")
