#!/usr/bin/env python3
"""Pixel-art body-part sprites for the ragdoll fighters.

    python3 tools/art/gen_fighter_sprites.py            # writes assets/sprites/fighters/<id>/*.png
    godot --headless --path . --import                   # then import them

Each part is pixelled at 2 texels per game unit (`DENSITY`) on a canvas whose centre is the part's
physics origin, so the game only has to centre the sprite on the body and scale it by 1/DENSITY.
Parts face +x (forward) with y pointing down, like the code-drawn art in fighter.gd.

Pixels are stored as (ramp, level) pairs so the shading passes can shift a pixel lighter or darker
along its material's colour ramp without losing knit or denim detail. Level 0 is the lightest.
"""
import math
import os
import sys

from PIL import Image

DENSITY = 2
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "sprites", "fighters")
OUTLINE = (0x1e, 0x18, 0x20)
# Light comes from above and in front, so shadows fall to the back and the bottom.
SHADOW_DIR = (-0.6, 0.8)


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


class Canvas:
    def __init__(self, w, h, ramps):
        self.w, self.h = w, h
        self.ox, self.oy = w // 2, h // 2
        self.ramps = {k: [hexc(c) for c in v] for k, v in ramps.items()}
        self.px = [[None] * w for _ in range(h)]

    # -- access (coordinates are relative to the part origin) --------------------------
    def get(self, x, y):
        X, Y = x + self.ox, y + self.oy
        if 0 <= X < self.w and 0 <= Y < self.h:
            return self.px[Y][X]
        return None

    def set(self, x, y, v, inside=False, only=None):
        X, Y = x + self.ox, y + self.oy
        if not (0 <= X < self.w and 0 <= Y < self.h):
            return
        cur = self.px[Y][X]
        if inside and cur is None:
            return
        if only and (cur is None or cur[0] not in only):
            return
        self.px[Y][X] = v

    def coords(self):
        for y in range(-self.oy, self.h - self.oy):
            for x in range(-self.ox, self.w - self.ox):
                yield x, y

    # -- shapes (a pixel is filled when its centre is inside) --------------------------
    def ellipse(self, cx, cy, rx, ry, v, **kw):
        for x, y in self.coords():
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                self.set(x, y, v, **kw)

    def poly(self, pts, v, **kw):
        for x, y in self.coords():
            if _inside(pts, x + 0.5, y + 0.5):
                self.set(x, y, v, **kw)

    def rect(self, x0, y0, x1, y1, v, **kw):
        for y in range(y0, y1):
            for x in range(x0, x1):
                self.set(x, y, v, **kw)

    def dots(self, pts, v, **kw):
        for x, y in pts:
            self.set(x, y, v, **kw)

    def line(self, x0, y0, x1, y1, v, **kw):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            t = i / n
            self.set(round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t), v, **kw)

    # -- shading ---------------------------------------------------------------------------
    def region(self, ramps):
        return {(x, y) for x, y in self.coords() if (p := self.get(x, y)) and p[0] in ramps}

    def band(self, region, direction, width, shift, offset=0.0):
        """Shift every pixel of `region` that is within `width` px of the region's edge in `direction`."""
        dx, dy = direction
        hits = []
        for (x, y) in region:
            for k in range(1, width + 1):
                d = k + offset
                if (round(x + dx * d), round(y + dy * d)) not in region:
                    hits.append((x, y))
                    break
        for x, y in hits:
            self.shift(x, y, shift)

    def shift(self, x, y, by):
        p = self.get(x, y)
        if p is None or p[0] == "raw":
            return
        ramp = self.ramps[p[0]]
        self.set(x, y, (p[0], max(0, min(len(ramp) - 1, p[1] + by))))

    def shade(self, ramps, shadow=3, light=1, deep=0):
        region = self.region(ramps)
        self.band(region, SHADOW_DIR, shadow, +1)
        if deep:
            self.band(region, SHADOW_DIR, deep, +1)
        if light:
            self.band(region, (-SHADOW_DIR[0], -SHADOW_DIR[1]), light, -1)

    # -- outline and export ----------------------------------------------------------------
    def outline(self, width=2):
        """A dark line around the silhouette, tinted a little by the colour it borders. Two texels
        (one game unit) wide by default, the same weight as the outlines of the code-drawn art."""
        self._outline_ring()
        for _ in range(width - 1):
            self._outline_ring(dark=True)

    def _outline_ring(self, dark=False):
        add = []
        for x, y in self.coords():
            if self.get(x, y) is not None:
                continue
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                p = self.get(nx, ny)
                if p is not None:
                    c = self.color(p)
                    if dark:
                        add.append((x, y, ("raw", OUTLINE)))
                        break
                    add.append((x, y, ("raw", tuple(round(OUTLINE[i] * 0.82 + c[i] * 0.18) for i in range(3)))))
                    break
        for x, y, v in add:
            self.set(x, y, v)

    def color(self, p):
        if p[0] == "raw":
            return p[1] if isinstance(p[1], tuple) else hexc(p[1])
        return self.ramps[p[0]][p[1]]

    def save(self, path):
        img = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        for x, y in self.coords():
            p = self.get(x, y)
            if p is not None:
                img.putpixel((x + self.ox, y + self.oy), self.color(p) + (255,))
        img.save(path)

    def copy(self):
        c = Canvas.__new__(Canvas)
        c.w, c.h, c.ox, c.oy, c.ramps = self.w, self.h, self.ox, self.oy, self.ramps
        c.px = [row[:] for row in self.px]
        return c


def _inside(pts, x, y):
    inside = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def raw(h):
    return ("raw", hexc(h))


# =====================================================================================
# Chris: bald dad, grey cable-knit sweater, jeans, dark sneakers with a yellow/blue patch.
# =====================================================================================

CHRIS = {
    "skin": ["#ffd9bd", "#f4b994", "#de9373", "#bd6d56", "#8f4c40"],
    "knit": ["#dcdae0", "#b7b5bd", "#95929f", "#75727f", "#56535f"],
    "denim": ["#6d98cc", "#4673ab", "#345a8a", "#25426a", "#1a2f4d"],
    "shoe": ["#6a6a78", "#474753", "#33333d", "#24242c"],
    "sole": ["#ffffff", "#e9e9ef", "#c2c2ce", "#9a9aaa"],
    "yellow": ["#ffe27a", "#f4c232", "#c9971c"],
    "blue": ["#7eaaff", "#3f7fe0", "#2c5cb0"],
}

SKIN, KNIT, DENIM = "skin", "knit", "denim"


def cable(c, cx, y0, y1, period=4):
    """A rope cable 4 px wide starting at column cx, between two deep purl grooves.
    Light strands run diagonally across it, each with a shadow on its lower side, so it reads as twisted."""
    for y in range(y0, y1):
        t = (y - y0) % period
        c.set(cx - 1, y, (KNIT, 3), only=[KNIT])
        c.set(cx + 4, y, (KNIT, 3), only=[KNIT])
        for i in range(4):
            k = (i - t) % period
            level = 0 if k in (0, 1) else (2 if k == 2 else 1)
            c.set(cx + i, y, (KNIT, level), only=[KNIT])


def knit_texture(c, x0, x1, y0, y1):
    """Plain knit between the cables: faint vertical stitch columns."""
    for y in range(y0, y1):
        for x in range(x0, x1):
            p = c.get(x, y)
            if p == (KNIT, 1) and x % 2 == 0 and y % 2 == 0:
                c.set(x, y, (KNIT, 2))


def ribbing(c, x0, x1, y0, y1, ramp=KNIT):
    for y in range(y0, y1):
        for x in range(x0, x1):
            p = c.get(x, y)
            if p and p[0] == ramp:
                c.set(x, y, (ramp, min(len(c.ramps[ramp]) - 1, p[1] + (1 if x % 2 else 0))))


# -- head ------------------------------------------------------------------------------

def chris_head_base():
    c = Canvas(36, 36, CHRIS)
    # Neck: in shadow under the jaw, it meets the sweater collar at the joint (y = 12).
    c.poly([(-6, 4), (3, 4), (3.5, 14), (-6.5, 14)], (SKIN, 2))
    c.rect(-6, 11, 4, 14, (SKIN, 3))
    # Skull, jaw and nose.
    c.ellipse(-0.5, -1.5, 11.6, 12.2, (SKIN, 1))
    c.poly([(2, 0), (10.6, -3.5), (11.4, 3.5), (10.4, 7.6), (7.6, 10.4), (3, 11.2), (-3, 9.6)], (SKIN, 1))
    c.poly([(10, -4.5), (13.6, 1.2), (12.8, 2.6), (10.4, 2.6)], (SKIN, 1))
    head = c.region([SKIN]) - {(x, y) for x, y in c.coords() if y >= 9 and x < -2}
    # Round shading: a wide soft shadow at the back, a deeper rim, light on the dome and brow.
    c.band(head, SHADOW_DIR, 5, +1)
    c.band(head, SHADOW_DIR, 2, +1)
    c.band(head, (0.55, -0.85), 2, -1)
    # The famous shine on the bald dome.
    c.dots([(-1, -11), (0, -11), (1, -11), (2, -11), (-2, -10), (-1, -10), (0, -10)], raw("#fff4ea"))
    c.dots([(3, -11), (1, -10), (-3, -9)], (SKIN, 0))
    # Ear, half way back: a rounded shell with a darker inner fold.
    c.ellipse(-3.5, 0.5, 2.6, 3.7, (SKIN, 2))
    c.dots([(-5, -3), (-6, -2), (-6, -1), (-6, 0), (-6, 1), (-6, 2), (-5, 3), (-4, 4)], (SKIN, 3))
    c.dots([(-4, -1), (-4, 0), (-3, 1), (-4, 2)], (SKIN, 3))
    c.dots([(-3, -2), (-2, -1)], (SKIN, 1))
    # Light stubble along the jaw: a sparse greyish speckle.
    for x, y in list(head):
        if y >= 5 and -2 <= x <= 9 and (x * 3 + y * 5) % 4 == 0 and c.get(x, y) == (SKIN, 1):
            c.set(x, y, raw("#dfa58a"))
    # Nose: a nostril and the shadow under it; a cheek line and a touch of blush.
    c.dots([(11, 1), (12, 2)], (SKIN, 3))
    c.dots([(12, -1), (12, 0)], (SKIN, 0))
    c.dots([(5, 1), (6, 1), (5, 2)], raw("#f2a08c"))
    c.dots([(9, 2), (9, 3)], (SKIN, 2))
    # Brow, a little heavy, set forward.
    c.dots([(5, -6), (6, -7), (7, -7), (8, -7), (9, -7), (10, -6), (6, -6), (7, -6), (8, -6)], raw("#5a3e30"))
    return c


EYE_WHITE = raw("#f6f2f2")
IRIS = raw("#4a74c0")
PUPIL = raw("#1e1820")
INK = raw("#2a1a22")
MOUTH_DARK = raw("#5a1e24")
LIP = raw("#a04a4a")
TONGUE = raw("#e86a78")
TEETH = raw("#ffffff")
SWEAT = raw("#8fd3ff")


def eye_open(c):
    c.dots([(6, -4), (7, -4), (8, -4), (9, -4)], INK)                # upper lid
    c.dots([(6, -3), (6, -2)], EYE_WHITE)
    c.dots([(7, -3), (8, -3), (7, -2), (8, -2)], IRIS)
    c.dots([(8, -3)], PUPIL)
    c.dots([(9, -3), (9, -2)], EYE_WHITE)
    c.dots([(7, -1), (8, -1)], (SKIN, 2))                             # lower lid


def smile(c):
    c.dots([(5, 5), (6, 6), (7, 6), (8, 6), (9, 6), (10, 5)], LIP)
    c.dots([(6, 7), (7, 7), (8, 7)], (SKIN, 0))


def sweat(c):
    c.dots([(-10, -14), (-11, -13), (-10, -13), (-11, -12), (-10, -12)], SWEAT)
    c.dots([(-10, -12)], raw("#ffffff"))


def chris_faces():
    faces = {}
    base = chris_head_base()

    f = base.copy(); eye_open(f); smile(f)
    faces["normal"] = f

    f = base.copy(); smile(f)
    f.dots([(6, -3), (7, -2), (8, -2), (9, -3)], INK)                 # closed, curved lid
    faces["blink"] = f

    f = base.copy()
    f.dots([(6, -5), (7, -4), (8, -3), (7, -2), (6, -1)], INK)        # >_<
    f.dots([(9, -3)], INK)
    f.ellipse(8, 6.5, 2.2, 2.6, MOUTH_DARK)                           # "OW!"
    f.dots([(7, 8), (8, 8)], TONGUE)
    f.dots([(6, 4), (7, 4), (8, 4), (9, 4)], LIP)
    sweat(f)
    faces["hurt"] = f

    f = base.copy()
    f.dots([(6, -3), (7, -3), (6, -2)], EYE_WHITE)
    f.dots([(8, -3), (8, -2), (7, -2)], PUPIL)
    f.dots([(5, -7), (6, -7), (7, -6), (8, -6), (9, -5), (10, -5)], raw("#3a2620"))   # angry brow
    f.dots([(6, -8), (7, -8), (8, -7), (9, -6)], (SKIN, 1))
    f.poly([(4.5, 4), (11.5, 3), (10.5, 8.5), (8, 9.8), (5.5, 8.4)], MOUTH_DARK)       # yelling
    f.dots([(5, 4), (6, 4), (7, 4), (8, 4), (9, 4), (10, 4), (11, 4)], TEETH)
    f.dots([(7, 8), (8, 8), (8, 9)], TONGUE)
    faces["shout"] = f

    f = base.copy()
    f.dots([(6, -5), (8, -5), (7, -4), (6, -3), (8, -3)], INK)        # x_x
    f.dots([(5, 6), (6, 5), (7, 6), (8, 5), (9, 6), (10, 5)], LIP)   # wobbly mouth
    f.dots([(8, 6), (8, 7), (9, 7)], TONGUE)                          # tongue lolling out
    faces["ko"] = f

    f = base.copy()
    f.ellipse(7.5, -3, 3.2, 3.4, INK)                                 # eye popping out
    f.ellipse(7.5, -3, 2.3, 2.5, EYE_WHITE)
    f.dots([(8, -3)], PUPIL)
    f.dots([(5, -9), (6, -10), (7, -10), (8, -10), (9, -9)], raw("#5a3e30"))   # brow shot up
    f.ellipse(8, 6.5, 2.2, 3.4, MOUTH_DARK)
    f.dots([(7, 9), (8, 9)], TONGUE)
    faces["sting_back"] = f

    f = base.copy()
    f.dots([(6, -4), (7, -3), (8, -3), (9, -4)], INK)                 # squeezed shut
    f.dots([(6, -2), (7, -2), (8, -2), (9, -2)], INK)
    f.dots([(5, -6), (6, -6), (7, -7), (8, -7), (9, -6)], raw("#5a3e30"))
    f.dots([(8, -1), (8, 0), (8, 1)], SWEAT)                          # a tear
    f.rect(5, 4, 11, 7, TEETH)                                        # gritted teeth
    f.dots([(5, 5), (6, 5), (7, 5), (8, 5), (9, 5), (10, 5)], raw("#7a6a72"))
    f.dots([(4, 4), (4, 5), (4, 6), (11, 4), (11, 5), (11, 6)], LIP)
    f.dots([(5, 3), (6, 3), (7, 3), (8, 3), (9, 3), (10, 3), (5, 7), (6, 7), (7, 7), (8, 7), (9, 7), (10, 7)], LIP)
    sweat(f)
    faces["sting_front"] = f

    for face in faces.values():
        face.outline()
    return faces


# -- torso -----------------------------------------------------------------------------

def chris_torso():
    c = Canvas(34, 44, CHRIS)
    # Jeans: the waist and seat under the sweater hem.
    c.poly([(-10.5, 8), (10.5, 8), (11, 19.5), (-11, 19.5)], (DENIM, 1))
    # The sweater hangs loose: a little blousy above the ribbed hem.
    c.poly([(-8.5, -18.5), (8.5, -18.5), (11.5, -15.5), (12.5, -9), (12, 0), (12.8, 7), (12.4, 12.5),
            (-12.4, 12.5), (-12.8, 7), (-12.6, 0), (-13, -9), (-11.5, -15.5)], (KNIT, 1))
    knit = c.region([KNIT])
    knit_texture(c, -12, 12, -15, 7)
    for cx in (-7, 0, 7):
        cable(c, cx, -15, 7)
    # Crew-neck collar: a ribbed band around the base of the neck.
    c.poly([(-8, -20), (7, -20), (8.6, -16.4), (-9.4, -16.4)], (KNIT, 1))
    ribbing(c, -10, 10, -20, -16)
    c.line(-9, -16, 8, -16, (KNIT, 3), inside=True)
    # Ribbed hem, gathered at the hips.
    c.line(-12, 7, 12, 7, (KNIT, 3), inside=True)
    ribbing(c, -13, 13, 8, 13)
    knit |= c.region([KNIT])
    c.band(knit, SHADOW_DIR, 6, +1)
    c.band(knit, SHADOW_DIR, 2, +1)
    c.band(knit, (0.6, -0.8), 2, -1)
    # A fold where the loose sweater drapes over the belly.
    c.dots([(9, 1), (8, 2), (7, 3), (6, 3)], (KNIT, 3), only=[KNIT])
    c.dots([(10, 0), (9, 0)], (KNIT, 0), only=[KNIT])
    # Jeans: belt-line shadow under the hem, a back pocket with orange stitching, the fly seam in front.
    denim = c.region([DENIM])
    c.band(denim, SHADOW_DIR, 4, +1)
    c.band(denim, (0, -1), 2, +1)
    c.rect(-10, 14, -4, 19, (DENIM, 2), only=[DENIM])
    c.line(-10, 14, -5, 14, raw("#c8954a"), only=[DENIM])
    c.line(-5, 14, -5, 18, raw("#c8954a"), only=[DENIM])
    c.dots([(8, 14), (8, 15), (7, 16), (6, 17), (5, 18)], (DENIM, 3), only=[DENIM])
    c.dots([(9, 15), (10, 14)], (DENIM, 0), only=[DENIM])
    c.outline()
    return c


# -- arms ------------------------------------------------------------------------------

def chris_upper_arm():
    c = Canvas(14, 28, CHRIS)
    c.poly([(-3.6, -12), (3.6, -12), (5, -8), (5, 9), (3.5, 12), (-3.5, 12), (-5, 9), (-5, -8)], (KNIT, 1))
    cable(c, -1, -10, 12)
    c.shade([KNIT], shadow=3, light=1)
    c.outline()
    return c


def chris_forearm():
    c = Canvas(16, 34, CHRIS)
    c.poly([(-4.6, -12), (4.6, -12), (4.8, 3), (-4.8, 3)], (KNIT, 1))
    cable(c, -1, -11, 2)
    c.shade([KNIT], shadow=3, light=1)
    # Ribbed cuff.
    c.poly([(-4.4, 2), (4.4, 2), (4.2, 7), (-4.2, 7)], (KNIT, 1))
    ribbing(c, -5, 5, 2, 7)
    c.line(-4, 2, 4, 2, (KNIT, 3))
    # A fist seen from the side: knuckles forward, fingers curled under, the thumb across the top.
    c.ellipse(0.6, 10, 5.2, 5.0, (SKIN, 1))
    c.shade([SKIN], shadow=2, light=1)
    c.dots([(2, 9), (3, 9), (4, 9), (2, 11), (3, 11), (4, 11), (2, 13), (3, 13)], (SKIN, 3))   # finger creases
    c.dots([(5, 8), (5, 10), (5, 12)], (SKIN, 0))                                               # knuckles
    c.dots([(-2, 7), (-1, 7), (0, 7), (1, 8), (2, 8)], (SKIN, 3))                              # thumb crease
    c.dots([(-1, 8), (0, 8)], (SKIN, 0))
    c.outline()
    return c


# -- legs ------------------------------------------------------------------------------

def chris_thigh():
    c = Canvas(16, 28, CHRIS)
    c.poly([(-5, -12), (5.4, -12), (5.6, 10), (4, 12), (-4, 12), (-5.4, 10)], (DENIM, 1))
    c.shade([DENIM], shadow=4, light=1)
    c.line(-2, -11, -2, 11, (DENIM, 2), only=[DENIM])          # outer seam
    c.line(-1, -11, -1, 11, (DENIM, 0), only=[DENIM])
    c.dots([(3, 2), (3, 5), (2, 8)], (DENIM, 2), only=[DENIM])  # a crease at the front
    c.outline()
    return c


def chris_shin():
    c = Canvas(28, 34, CHRIS)
    # Jeans, bunching a little at the ankle.
    c.poly([(-5, -12), (5, -12), (5.4, 2), (6, 6), (-6, 6), (-5.4, 2)], (DENIM, 1))
    c.shade([DENIM], shadow=4, light=1)
    c.line(-2, -11, -2, 5, (DENIM, 2), only=[DENIM])
    c.line(-1, -11, -1, 5, (DENIM, 0), only=[DENIM])
    c.dots([(-4, 2), (-3, 3), (3, 1), (4, 2), (2, 4), (3, 4)], (DENIM, 3), only=[DENIM])   # folds
    c.dots([(-3, 2), (2, 1)], (DENIM, 0), only=[DENIM])
    # The sneaker: dark upper, toe cap, white sole, a yellow heel patch and a blue side stripe.
    c.poly([(-6.5, 4), (3.5, 4), (9, 7), (11.6, 10), (11.6, 13), (-6.5, 13)], ("shoe", 1))
    c.shade(["shoe"], shadow=2, light=1)
    c.poly([(-6.5, 12), (11.8, 12), (11.6, 15), (-6.5, 15)], ("sole", 1))
    c.line(-6, 14, 11, 14, ("sole", 2))
    c.dots([(x, 14) for x in range(-5, 11, 3)], ("sole", 3))
    c.poly([(-6.5, 5), (-2.5, 5), (-1.5, 11.5), (-6.5, 11.5)], ("yellow", 1))
    c.shade(["yellow"], shadow=1, light=1)
    c.poly([(-1, 9), (6, 8), (7, 10), (-1, 11)], ("blue", 1))
    c.dots([(0, 9), (1, 9)], ("blue", 0))
    c.dots([(1, 5), (3, 6), (5, 7)], ("sole", 1))                 # laces
    c.dots([(2, 5), (4, 6), (6, 7)], ("sole", 2))
    c.dots([(9, 9), (10, 10), (10, 11)], ("shoe", 0))              # toe cap shine
    c.outline()
    return c


# -- portrait --------------------------------------------------------------------------

def chris_portrait():
    """Head and shoulders from the front, for the character select and the HUD cards.
    One texel per portrait unit; the origin matches FighterPortrait's centre point."""
    c = Canvas(64, 58, CHRIS)
    front_shadow = (0.6, 0.8)
    # The sweater: shoulders, three cables down the chest and a ribbed crew neck.
    c.poly([(-24, 29), (-22, 13.5), (-15, 9.5), (-6, 8), (6, 8), (15, 9.5), (22, 13.5), (24, 29)], (KNIT, 1))
    for cx in (-15, -2, 11):
        cable(c, cx, 11, 29)
    # The body carries on below the frame, so the bottom edge is not shaded.
    sweater = c.region([KNIT]) | {(x, y) for x in range(-24, 25) for y in range(29, 34)}
    c.band(sweater, front_shadow, 4, +1)
    c.band(sweater, (-0.6, -0.8), 1, -1)
    c.dots([(-17, 14), (-17, 15), (-16, 16), (16, 14), (16, 15), (15, 16)], (KNIT, 3))   # arm-hole seams
    # Neck, in shadow under the chin, and a ribbed crew neck around it.
    c.rect(-5, 2, 5, 10, (SKIN, 2))
    c.ellipse(0, 9.5, 8.6, 3.0, (KNIT, 1))
    ribbing(c, -9, 9, 7, 13)
    c.ellipse(0, 8.6, 5.6, 1.8, (SKIN, 3))
    c.dots([(x, 12) for x in range(-6, 6)], (KNIT, 3), only=[KNIT])
    # Ears, then the head: a bald dome and a jaw that narrows to the chin.
    for side in (-1, 1):
        c.ellipse(side * 10.4, -4.5, 2.0, 3.0, (SKIN, 2))
        c.dots([(side * 10 - (1 if side > 0 else 0), y) for y in (-5, -4)], (SKIN, 3))
    c.ellipse(0, -7, 10.6, 12.2, (SKIN, 1))
    c.poly([(-10, -4), (10, -4), (9.2, 1), (6.4, 5.4), (2.4, 7.2), (-2.4, 7.2), (-6.4, 5.4), (-9.2, 1)], (SKIN, 1))
    head = {(x, y) for (x, y) in c.region([SKIN]) if y < 8 and abs(x) <= 9.5 or y < -2 and abs(x) <= 10}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    c.dots([(-5, -17), (-4, -17), (-3, -17), (-6, -16), (-5, -16), (-4, -16), (-6, -15)], raw("#fff4ea"))
    c.dots([(-2, -17), (-3, -16), (-7, -14)], (SKIN, 0))
    # Stubble around the jaw.
    for x, y in list(head):
        if (y >= 1 or abs(x) >= 7 and y >= -2) and (x * 3 + y * 5) % 4 == 0 and c.get(x, y) == (SKIN, 1):
            c.set(x, y, raw("#dfa58a"))
    # Brows, eyes, nose, smile, cheeks.
    brow = raw("#5a3e30")
    c.dots([(-8, -9), (-7, -10), (-6, -10), (-5, -10), (-4, -10), (-7, -9), (-6, -9)], brow)
    c.dots([(7, -9), (6, -10), (5, -10), (4, -10), (3, -10), (6, -9), (5, -9)], brow)
    for ex in (-6, 5):
        c.dots([(ex - 1, -7), (ex, -7), (ex + 1, -7), (ex + 2, -7)], INK)
        c.dots([(ex - 1, -6), (ex + 2, -6)], EYE_WHITE)
        c.dots([(ex, -6), (ex + 1, -6), (ex, -5), (ex + 1, -5)], IRIS)
        c.dots([(ex + 1, -6) if ex < 0 else (ex, -6)], PUPIL)
        c.dots([(ex - 1, -5), (ex + 2, -5)], EYE_WHITE)
        c.dots([(ex, -4), (ex + 1, -4)], (SKIN, 2))
    c.dots([(1, -5), (1, -4), (1, -3), (2, -2)], (SKIN, 2))          # nose
    c.dots([(-2, -1), (2, -1), (-1, 0), (0, 0), (1, 0)], (SKIN, 3))
    c.dots([(0, -2), (-1, -2)], (SKIN, 0))
    c.dots([(-4, 2), (-3, 3), (-2, 3), (-1, 3), (0, 3), (1, 3), (2, 3), (3, 2), (4, 1)], LIP)
    c.dots([(-2, 4), (-1, 4), (0, 4), (1, 4)], (SKIN, 0))
    c.dots([(-7, -2), (-6, -2), (6, -2), (7, -2)], raw("#f2a08c"))
    c.outline(width=1)
    return c


# =====================================================================================

def build(fid, parts):
    out = os.path.join(OUT, fid)
    os.makedirs(out, exist_ok=True)
    for name, canvas in parts.items():
        canvas.save(os.path.join(out, name + ".png"))
    print(f"{fid}: {len(parts)} sprites -> {os.path.relpath(out)}")


def chris():
    parts = {"head_" + k: v for k, v in chris_faces().items()}
    parts.update({"torso": chris_torso(), "upper_arm": chris_upper_arm(), "lower_arm": chris_forearm(),
                  "upper_leg": chris_thigh(), "lower_leg": chris_shin(), "portrait": chris_portrait()})
    return parts


FIGHTERS = {"chris": chris}

if __name__ == "__main__":
    for fid in sys.argv[1:] or FIGHTERS:
        build(fid, FIGHTERS[fid]())
