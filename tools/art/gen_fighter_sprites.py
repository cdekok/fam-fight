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

def skull(c, nose="adult"):
    """The side-view head every human fighter shares: neck, skull, jaw, nose, an ear and round shading.
    Returns the head region (without the neck), for hair and stubble passes."""
    # Neck: in shadow under the jaw, it meets the collar at the joint (y = 12).
    c.poly([(-6, 4), (3, 4), (3.5, 14), (-6.5, 14)], (SKIN, 2))
    c.rect(-6, 11, 4, 14, (SKIN, 3))
    # Skull, jaw and nose.
    c.ellipse(-0.5, -1.5, 11.6, 12.2, (SKIN, 1))
    c.poly([(2, 0), (10.6, -3.5), (11.4, 3.5), (10.4, 7.6), (7.6, 10.4), (3, 11.2), (-3, 9.6)], (SKIN, 1))
    if nose == "adult":
        c.poly([(10, -4.5), (13.6, 1.2), (12.8, 2.6), (10.4, 2.6)], (SKIN, 1))
    else:   # a small, snub nose
        c.poly([(10.4, -2.5), (12.8, 1.4), (12, 2.6), (10.4, 2.6)], (SKIN, 1))
    head = c.region([SKIN]) - {(x, y) for x, y in c.coords() if y >= 9 and x < -2}
    # Round shading: a wide soft shadow at the back, a deeper rim, light on the dome and brow.
    c.band(head, SHADOW_DIR, 5, +1)
    c.band(head, SHADOW_DIR, 2, +1)
    c.band(head, (0.55, -0.85), 2, -1)
    # Ear, half way back: a rounded shell with a darker inner fold.
    c.ellipse(-3.5, 0.5, 2.6, 3.7, (SKIN, 2))
    c.dots([(-5, -3), (-6, -2), (-6, -1), (-6, 0), (-6, 1), (-6, 2), (-5, 3), (-4, 4)], (SKIN, 3))
    c.dots([(-4, -1), (-4, 0), (-3, 1), (-4, 2)], (SKIN, 3))
    c.dots([(-3, -2), (-2, -1)], (SKIN, 1))
    # Nose: a nostril and the shadow under it; a cheek line and a touch of blush.
    if nose == "adult":
        c.dots([(11, 1), (12, 2)], (SKIN, 3))
        c.dots([(12, -1), (12, 0)], (SKIN, 0))
    else:
        c.dots([(11, 2)], (SKIN, 3))
        c.dots([(12, 0)], (SKIN, 0))
    c.dots([(5, 1), (6, 1), (5, 2)], raw("#f2a08c"))
    c.dots([(9, 2), (9, 3)], (SKIN, 2))
    return head


def chris_head_base():
    c = Canvas(36, 36, CHRIS)
    head = skull(c)
    # The famous shine on the bald dome.
    c.dots([(-1, -11), (0, -11), (1, -11), (2, -11), (-2, -10), (-1, -10), (0, -10)], raw("#fff4ea"))
    c.dots([(3, -11), (1, -10), (-3, -9)], (SKIN, 0))
    # Light stubble along the jaw: a sparse greyish speckle.
    for x, y in list(head):
        if y >= 5 and -2 <= x <= 9 and (x * 3 + y * 5) % 4 == 0 and c.get(x, y) == (SKIN, 1):
            c.set(x, y, raw("#dfa58a"))
    # Brow, a little heavy, set forward.
    c.dots([(5, -6), (6, -7), (7, -7), (8, -7), (9, -7), (10, -6), (6, -6), (7, -6), (8, -6)], raw("#5a3e30"))
    return c


EYE_WHITE = raw("#f6f2f2")
IRIS = raw("#4a74c0")
PUPIL = raw("#1e1820")
INK = raw("#2a1a22")
MOUTH_DARK = raw("#5a1e24")
TONGUE = raw("#e86a78")
TEETH = raw("#ffffff")
SWEAT = raw("#8fd3ff")


class Face:
    """What differs between the fighters' expressions: eye colour, brows, lips and lashes."""
    def __init__(self, iris="#4a74c0", brow="#5a3e30", angry_brow="#3a2620", lip="#a04a4a", lashes=False):
        self.iris, self.brow, self.angry_brow, self.lip = raw(iris), raw(brow), raw(angry_brow), raw(lip)
        self.lashes = lashes


def eye_open(c, face):
    c.dots([(6, -4), (7, -4), (8, -4), (9, -4)], INK)                # upper lid
    if face.lashes:
        c.dots([(10, -5), (10, -4)], INK)
    c.dots([(6, -3), (6, -2)], EYE_WHITE)
    c.dots([(7, -3), (8, -3), (7, -2), (8, -2)], face.iris)
    c.dots([(8, -3)], PUPIL)
    c.dots([(9, -3), (9, -2)], EYE_WHITE)
    c.dots([(7, -1), (8, -1)], (SKIN, 2))                             # lower lid


def smile(c, face):
    c.dots([(5, 5), (6, 6), (7, 6), (8, 6), (9, 6), (10, 5)], face.lip)
    c.dots([(6, 7), (7, 7), (8, 7)], (SKIN, 0))


def sweat(c):
    c.dots([(-10, -14), (-11, -13), (-10, -13), (-11, -12), (-10, -12)], SWEAT)
    c.dots([(-10, -12)], raw("#ffffff"))


def make_faces(base, face):
    """Every expression the game asks for, drawn over a copy of `base` (the head without a face)."""
    faces = {}
    LIP = face.lip

    f = base.copy(); eye_open(f, face); smile(f, face)
    faces["normal"] = f

    f = base.copy(); smile(f, face)
    f.dots([(6, -3), (7, -2), (8, -2), (9, -3)], INK)                 # closed, curved lid
    if face.lashes:
        f.dots([(10, -3)], INK)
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
    f.dots([(5, -7), (6, -7), (7, -6), (8, -6), (9, -5), (10, -5)], face.angry_brow)   # angry brow
    for x, y in [(6, -8), (7, -8), (8, -7), (9, -6)]:                  # skin where the brow used to be
        if (p := f.get(x, y)) and p[0] != "hair":
            f.set(x, y, (SKIN, 1))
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
    f.dots([(5, -9), (6, -10), (7, -10), (8, -10), (9, -9)], face.brow)   # brow shot up
    f.ellipse(8, 6.5, 2.2, 3.4, MOUTH_DARK)
    f.dots([(7, 9), (8, 9)], TONGUE)
    faces["sting_back"] = f

    f = base.copy()
    f.dots([(6, -4), (7, -3), (8, -3), (9, -4)], INK)                 # squeezed shut
    f.dots([(6, -2), (7, -2), (8, -2), (9, -2)], INK)
    f.dots([(5, -6), (6, -6), (7, -7), (8, -7), (9, -6)], face.brow)
    f.dots([(8, -1), (8, 0), (8, 1)], SWEAT)                          # a tear
    f.rect(5, 4, 11, 7, TEETH)                                        # gritted teeth
    f.dots([(5, 5), (6, 5), (7, 5), (8, 5), (9, 5), (10, 5)], raw("#7a6a72"))
    f.dots([(4, 4), (4, 5), (4, 6), (11, 4), (11, 5), (11, 6)], LIP)
    f.dots([(5, 3), (6, 3), (7, 3), (8, 3), (9, 3), (10, 3), (5, 7), (6, 7), (7, 7), (8, 7), (9, 7), (10, 7)], LIP)
    sweat(f)
    faces["sting_front"] = f

    # A light hit: one eye squeezed into a squint, brows crumpled, a lopsided grimace.
    f = base.copy()
    f.dots([(6, -3), (7, -4), (8, -4), (9, -3)], INK)
    f.dots([(7, -2), (8, -2)], INK)
    f.dots([(5, -6), (6, -7), (7, -6), (8, -7), (9, -6)], face.brow)
    f.rect(6, 4, 10, 6, TEETH)
    f.dots([(6, 5), (7, 5), (8, 5), (9, 5)], raw("#7a6a72"))
    f.dots([(5, 5), (6, 3), (7, 3), (8, 3), (9, 4), (10, 4), (6, 6), (7, 6), (8, 6), (9, 6), (10, 5)], LIP)
    sweat(f)
    faces["wince"] = f

    # Launched: eyes like saucers with pinprick pupils, brows flying off, a big screaming mouth.
    f = base.copy()
    f.ellipse(7.5, -3, 3.0, 3.2, INK)
    f.ellipse(7.5, -3, 2.2, 2.4, EYE_WHITE)
    f.dots([(8, -3)], PUPIL)
    f.dots([(5, -9), (6, -10), (7, -10), (8, -10), (9, -10), (10, -9)], face.brow)
    f.ellipse(8, 6.5, 2.7, 3.8, MOUTH_DARK)
    f.dots([(7, 3), (8, 3), (9, 3)], TEETH)
    f.dots([(7, 9), (8, 9), (8, 8)], TONGUE)
    sweat(f)
    f.dots([(-12, -9), (-13, -8), (-12, -8)], SWEAT)
    faces["launch"] = f

    # Dazed: a spiral for an eye and a wobbly, slack mouth with the tongue to one side.
    f = base.copy()
    f.dots([(6, -4), (7, -5), (8, -5), (9, -4), (10, -3), (9, -2), (8, -1), (7, -1), (6, -2), (7, -3), (8, -3)], INK)
    f.dots([(8, -4), (8, -2), (7, -2), (9, -3)], EYE_WHITE)
    f.dots([(5, 6), (6, 5), (7, 6), (8, 5), (9, 6), (10, 5)], LIP)
    f.dots([(9, 7), (10, 7), (10, 6)], TONGUE)
    faces["dizzy"] = f

    # Back on their feet and cross: a narrowed eye under a scowl, teeth gritted in a frown.
    f = base.copy()
    for x, y in [(5, -7), (6, -7), (7, -7), (8, -7), (9, -7), (10, -6), (6, -6), (7, -6), (8, -6)]:
        if (p := f.get(x, y)) and p[0] != "hair":
            f.set(x, y, (SKIN, 1))
    f.dots([(6, -3), (7, -3), (8, -3), (9, -3), (10, -3)], INK)
    f.dots([(6, -2)], EYE_WHITE)
    f.dots([(7, -2), (8, -2)], face.iris)
    f.dots([(8, -2)], PUPIL)
    f.dots([(9, -2)], EYE_WHITE)
    f.dots([(4, -6), (5, -6), (6, -5), (7, -5), (8, -4), (9, -4)], face.angry_brow)
    f.rect(5, 5, 10, 6, TEETH)
    f.dots([(5, 6), (6, 6), (7, 6), (8, 6), (9, 6)], raw("#7a6a72"))
    f.dots([(4, 7), (5, 4), (6, 4), (7, 4), (8, 4), (9, 4), (10, 4), (11, 7)], LIP)
    faces["angry"] = f

    for f in faces.values():
        f.outline()
    return faces


def chris_faces():
    return make_faces(chris_head_base(), Face())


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
    c.dots([(-4, 2), (-3, 3), (-2, 3), (-1, 3), (0, 3), (1, 3), (2, 3), (3, 2), (4, 1)], raw("#a04a4a"))
    c.dots([(-2, 4), (-1, 4), (0, 4), (1, 4)], (SKIN, 0))
    c.dots([(-7, -2), (-6, -2), (6, -2), (7, -2)], raw("#f2a08c"))
    c.outline(width=1)
    return c



# =====================================================================================
# Kai: 9 years old, messy brown mop, charcoal hoodie with a glowing gamepad logo,
# grey joggers and blue light-up sneakers. The game shrinks him with body_scale/head_scale.
# =====================================================================================

KAI = {
    "skin": ["#ffe2c8", "#f6c39a", "#e0a07c", "#c27e60", "#93584a"],
    "hair": ["#a8764e", "#7c5434", "#5a3622", "#3f2416", "#28160c"],
    "fleece": ["#666372", "#4b4955", "#3b3944", "#2e2c36", "#23212a"],
    "jog": ["#85828f", "#686572", "#53505d", "#413f4a", "#302e37"],
    "shoe": ["#8cbcff", "#4a8af0", "#2f63c8", "#22489a", "#173270"],
    "sole": ["#f2f8ff", "#c8dcf6", "#9ab8e0", "#7090c0"],
}
FLEECE, JOG = "fleece", "jog"
GLOW = raw("#4fe3ea")
GLOW_HOT = raw("#b8fbff")
LED = raw("#6dff8a")
LED_HOT = raw("#e0ffe6")


def strands(c, lines, level):
    """Darker (or lighter) hair strands, only where there is hair."""
    for x0, y0, x1, y1 in lines:
        c.line(x0, y0, x1, y1, ("hair", level), only=["hair"])


def kai_head_base():
    c = Canvas(40, 44, KAI)
    skull(c, nose="kid")
    # A shaggy mop: tufts sticking up and out, bangs falling over the forehead to the brow,
    # the back covering the nape. The ear peeks out underneath.
    c.poly([(8.6, -5.2), (12.6, -7.4), (11.2, -9.6), (14.4, -12.2), (10.6, -13.6), (11.8, -17.6), (7.2, -15.6),
            (5.4, -20), (2.2, -16.4), (-0.8, -20.6), (-3.2, -16.6), (-7.6, -19.2), (-8.2, -15.2), (-13, -16.2),
            (-12.2, -12), (-16.4, -10.2), (-13.6, -7.2), (-16.2, -3.4), (-13.2, -2.2), (-14.6, 2.6), (-11.2, 1.4),
            (-10.6, 5.4), (-8.2, 1.6), (-7, -3), (-5.4, -4.6), (-1.6, -4.8), (0.6, -6.6), (2.4, -3.6),
            (3.6, -6.8), (5.6, -4.6), (6.8, -7.2)], ("hair", 2))
    hair = c.region(["hair"])
    c.band(hair, SHADOW_DIR, 3, +1)
    c.band(hair, SHADOW_DIR, 1, +1)
    c.band(hair, (0.5, -0.85), 2, -1)
    # Strand partings and a glossy streak across the crown.
    strands(c, [(-1, -15, 1, -9), (4, -15, 5, -9), (-6, -14, -5, -8), (-10, -11, -9, -6), (8, -12, 8, -8),
                (-12, -6, -11, -2), (2, -9, 2, -6)], 4)
    strands(c, [(-7, -13, -3, -15), (-2, -15, 3, -14), (-10, -9, -9, -11)], 0)
    c.dots([(6, -13), (7, -12), (10, -10), (-13, -1), (-12, 1)], ("hair", 1))
    # Brow, half under the bangs.
    c.dots([(6, -6), (7, -6), (8, -6), (9, -6)], ("hair", 3))
    return c


def kai_faces():
    return make_faces(kai_head_base(), Face(iris="#6a4026", brow="#3f2416", angry_brow="#28160c", lip="#c46a60"))


def gamepad(c, x, y):
    """The glowing gamepad logo, 9 x 5 texels with its top-left at (x, y)."""
    body = [(x + 1, y), (x + 2, y), (x + 3, y), (x + 4, y), (x + 5, y), (x + 6, y), (x + 7, y),
            (x, y + 1), (x + 8, y + 1), (x, y + 2), (x + 8, y + 2), (x, y + 3), (x + 8, y + 3),
            (x + 1, y + 4), (x + 2, y + 4), (x + 3, y + 3), (x + 4, y + 3), (x + 5, y + 3), (x + 6, y + 4), (x + 7, y + 4)]
    c.dots(body, GLOW)
    c.dots([(x + 2, y + 1), (x + 1, y + 2), (x + 2, y + 2), (x + 3, y + 2), (x + 2, y + 3)], GLOW_HOT)   # d-pad
    c.dots([(x + 6, y + 1)], raw("#ffd84a"))
    c.dots([(x + 7, y + 2)], raw("#ff5a6e"))
    c.dots([(x + 5, y + 2)], raw("#7dff8f"))


def kai_torso():
    c = Canvas(40, 52, KAI)
    # Joggers: the waist and seat under the hoodie.
    c.poly([(-10.5, 8), (10.5, 8), (11, 19.5), (-11, 19.5)], (JOG, 1))
    # The hood, bunched up behind the neck.
    c.poly([(-2, -18), (-6, -23.5), (-12, -23), (-15.5, -18), (-15, -12), (-11, -9), (-8, -15)], (FLEECE, 1))
    # The hoodie: roomy, a little blousy above the ribbed hem.
    c.poly([(-8.5, -18.5), (8.5, -18.5), (11.5, -15.5), (12.5, -9), (12.2, 0), (12.8, 7), (12.4, 12.5),
            (-12.4, 12.5), (-12.8, 7), (-12.6, 0), (-13, -9), (-11.5, -15.5)], (FLEECE, 1))
    fleece = c.region([FLEECE])
    c.band(fleece, SHADOW_DIR, 6, +1)
    c.band(fleece, SHADOW_DIR, 2, +1)
    c.band(fleece, (0.6, -0.8), 2, -1)
    # The inside of the hood, and its rim catching the light.
    c.poly([(-3, -19), (-6, -22), (-10, -21), (-11, -17), (-7, -16)], (FLEECE, 4))
    c.dots([(-7, -23), (-8, -23), (-9, -23), (-10, -22), (-12, -21), (-13, -20)], (FLEECE, 0))
    # Collar seam, a drawstring with its aglet, the kangaroo pocket and the ribbed hem.
    c.line(-7, -17, 8, -17, (FLEECE, 3), only=[FLEECE])
    c.line(8, -16, 9, -6, raw("#d8d8dc"))
    c.dots([(9, -5), (9, -4)], raw("#9a9aa2"))
    c.line(1, 0, 12, 0, (FLEECE, 3), only=[FLEECE])
    c.line(1, 1, 12, 1, (FLEECE, 0), only=[FLEECE])
    c.line(1, 1, 3, 6, (FLEECE, 4), only=[FLEECE])
    c.line(-12, 7, 12, 7, (FLEECE, 3), inside=True)
    ribbing(c, -13, 13, 8, 13, ramp=FLEECE)
    # A soft fold across the belly and one at the back.
    c.dots([(9, -3), (8, -2), (7, -2)], (FLEECE, 3), only=[FLEECE])
    c.dots([(-9, 3), (-8, 4), (-7, 4)], (FLEECE, 3), only=[FLEECE])
    gamepad(c, 2, -14)
    # Joggers: shadow under the hem, a side seam and a pocket slit.
    jog = c.region([JOG])
    c.band(jog, SHADOW_DIR, 4, +1)
    c.band(jog, (0, -1), 2, +1)
    c.line(-1, 13, -1, 19, (JOG, 3), only=[JOG])
    c.line(0, 13, 0, 19, (JOG, 0), only=[JOG])
    c.dots([(4, 13), (5, 14), (6, 15), (7, 16)], (JOG, 3), only=[JOG])
    c.outline()
    return c


def kai_upper_arm():
    c = Canvas(14, 28, KAI)
    c.poly([(-3.6, -12), (3.6, -12), (5, -8), (5, 9), (3.5, 12), (-3.5, 12), (-5, 9), (-5, -8)], (FLEECE, 1))
    c.shade([FLEECE], shadow=3, light=1)
    c.dots([(2, 2), (1, 3), (0, 3)], (FLEECE, 3), only=[FLEECE])     # a crease at the elbow side
    c.dots([(-1, -6), (-2, -5)], (FLEECE, 0), only=[FLEECE])
    c.outline()
    return c


def fist(c):
    """A fist seen from the side: knuckles forward, fingers curled under, the thumb across the top."""
    c.ellipse(0.6, 10, 5.2, 5.0, (SKIN, 1))
    c.shade([SKIN], shadow=2, light=1)
    c.dots([(2, 9), (3, 9), (4, 9), (2, 11), (3, 11), (4, 11), (2, 13), (3, 13)], (SKIN, 3))   # finger creases
    c.dots([(5, 8), (5, 10), (5, 12)], (SKIN, 0))                                               # knuckles
    c.dots([(-2, 7), (-1, 7), (0, 7), (1, 8), (2, 8)], (SKIN, 3))                              # thumb crease
    c.dots([(-1, 8), (0, 8)], (SKIN, 0))


def sleeve_forearm(ramps, cloth):
    c = Canvas(16, 34, ramps)
    c.poly([(-4.6, -12), (4.6, -12), (4.8, 3), (-4.8, 3)], (cloth, 1))
    c.shade([cloth], shadow=3, light=1)
    c.dots([(1, -4), (2, -3), (3, -3)], (cloth, 3), only=[cloth])
    # Ribbed cuff.
    c.poly([(-4.4, 2), (4.4, 2), (4.2, 7), (-4.2, 7)], (cloth, 1))
    ribbing(c, -5, 5, 2, 7, ramp=cloth)
    c.line(-4, 2, 4, 2, (cloth, 3))
    fist(c)
    c.outline()
    return c


def kai_thigh():
    c = Canvas(16, 28, KAI)
    c.poly([(-5.2, -12), (5.6, -12), (5.8, 10), (4, 12), (-4, 12), (-5.6, 10)], (JOG, 1))
    c.shade([JOG], shadow=4, light=1)
    c.line(-1, -11, -1, 11, (JOG, 3), only=[JOG])               # side seam
    c.line(0, -11, 0, 11, (JOG, 0), only=[JOG])
    c.dots([(3, 3), (4, 4), (2, 7), (3, 8)], (JOG, 3), only=[JOG])   # soft wrinkles
    c.outline()
    return c


def kai_shin():
    c = Canvas(30, 36, KAI)
    # Joggers, bunched above the elastic cuff at the ankle.
    c.poly([(-5.2, -12), (5.2, -12), (5.8, 0), (-5.8, 0)], (JOG, 1))
    c.shade([JOG], shadow=4, light=1)
    c.line(-1, -11, -1, 0, (JOG, 3), only=[JOG])
    c.line(0, -11, 0, 0, (JOG, 0), only=[JOG])
    c.dots([(-4, -3), (-3, -2), (2, -4), (3, -3), (4, -3), (-2, -6), (3, -7)], (JOG, 3), only=[JOG])
    c.poly([(-5, 0), (5, 0), (4.6, 4.5), (-4.6, 4.5)], (JOG, 2))
    ribbing(c, -5, 5, 0, 5, ramp=JOG)
    # A chunky light-up sneaker: blue upper, white laces, a pale sole with glowing green dots.
    c.poly([(-6.5, 3), (3.5, 3), (9, 6), (12.4, 9.6), (12.4, 13), (-6.5, 13)], ("shoe", 1))
    c.shade(["shoe"], shadow=2, light=1)
    c.poly([(-6.5, 12), (12.6, 12), (12.4, 16), (-6.5, 16)], ("sole", 1))
    c.line(-6, 15, 12, 15, ("sole", 2))
    c.line(-6, 12, 12, 12, ("sole", 0))
    c.dots([(1, 4), (3, 5), (5, 6), (7, 7)], ("sole", 0))           # laces
    c.dots([(2, 4), (4, 5), (6, 6)], ("sole", 2))
    c.line(-5, 6, -1, 10, ("shoe", 3))                              # a side panel
    c.line(-1, 10, 8, 10, ("shoe", 3))
    c.dots([(10, 9), (11, 10), (11, 11)], ("shoe", 0))              # toe shine
    for x in (-4, 0, 4, 8):                                         # the lights in the sole
        c.dots([(x, 13), (x + 1, 13), (x, 14), (x + 1, 14)], LED)
        c.dots([(x, 13)], LED_HOT)
    c.dots([(-4, 7), (-3, 7), (-4, 8), (-3, 8)], LED)               # and one on the heel
    c.dots([(-4, 7)], LED_HOT)
    c.outline()
    return c


def kai_portrait():
    c = Canvas(64, 58, KAI)
    front_shadow = (0.6, 0.8)
    # The hood behind the neck, then the hoodie's shoulders.
    c.ellipse(0, 9, 11, 5.5, (FLEECE, 2))
    c.poly([(-24, 29), (-22, 13.5), (-15, 9.5), (-6, 8), (6, 8), (15, 9.5), (22, 13.5), (24, 29)], (FLEECE, 1))
    hoodie = c.region([FLEECE]) | {(x, y) for x in range(-24, 25) for y in range(29, 34)}
    c.band(hoodie, front_shadow, 4, +1)
    c.band(hoodie, (-0.6, -0.8), 1, -1)
    c.dots([(-17, 14), (-17, 15), (-16, 16), (16, 14), (16, 15), (15, 16)], (FLEECE, 3))   # arm-hole seams
    # Neck and the hood's opening around it.
    c.rect(-5, 2, 5, 10, (SKIN, 2))
    c.ellipse(0, 9, 8.6, 3.2, (FLEECE, 0))
    c.ellipse(0, 8.6, 6.6, 2.2, (FLEECE, 4))
    c.ellipse(0, 8.2, 5, 1.6, (SKIN, 3))
    # Drawstrings and the glowing logo on his left chest.
    c.line(-3, 11, -3, 19, raw("#d8d8dc"))
    c.line(3, 11, 3, 18, raw("#d8d8dc"))
    c.dots([(-3, 20), (3, 19)], raw("#9a9aa2"))
    gamepad(c, 8, 15)
    # Ears, head, then the mop of hair over it.
    for side in (-1, 1):
        c.ellipse(side * 10.2, -3.5, 2.0, 3.0, (SKIN, 2))
        c.dots([(side * 10 - (1 if side > 0 else 0), y) for y in (-4, -3)], (SKIN, 3))
    c.ellipse(0, -6, 10.2, 11.4, (SKIN, 1))
    c.poly([(-9.6, -4), (9.6, -4), (8.8, 1), (6, 5), (2.2, 6.6), (-2.2, 6.6), (-6, 5), (-8.8, 1)], (SKIN, 1))
    head = {(x, y) for (x, y) in c.region([SKIN]) if y < 8 and abs(x) <= 9.5 or y < -2 and abs(x) <= 10}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    c.poly([(-12.5, 2), (-14.5, -4), (-13, -6.5), (-15.5, -11), (-12, -12.5), (-12.5, -17), (-8, -17), (-6.5, -21.5),
            (-2.5, -19.5), (0.5, -23), (3, -19.5), (7.5, -21), (8, -17), (12.5, -17.5), (12, -13), (15.5, -11),
            (13, -7), (14.5, -3), (12.5, 2), (11, -5), (9.5, -9.5), (7.5, -7.5), (5.5, -11), (3, -8.5),
            (0.5, -11.5), (-2, -8.5), (-4.5, -11), (-7, -7.5), (-9.5, -10), (-11, -5)], ("hair", 2))
    hair = c.region(["hair"])
    c.band(hair, front_shadow, 2, +1)
    c.band(hair, (-0.6, -0.8), 2, -1)
    strands(c, [(-5, -16, -4, -11), (0, -17, 1, -12), (5, -16, 6, -11), (-10, -12, -10, -7), (10, -12, 11, -7)], 4)
    strands(c, [(-8, -15, -4, -17), (-2, -18, 4, -17)], 0)
    # Brows, eyes, nose, smile, cheeks.
    for ex in (-5, 4):
        c.dots([(ex - 1, -8), (ex, -9), (ex + 1, -9), (ex + 2, -8)], ("hair", 3))
        c.dots([(ex - 1, -6), (ex, -6), (ex + 1, -6), (ex + 2, -6)], INK)
        c.dots([(ex - 1, -5), (ex + 2, -5), (ex - 1, -4), (ex + 2, -4)], EYE_WHITE)
        c.dots([(ex, -5), (ex + 1, -5), (ex, -4), (ex + 1, -4)], raw("#6a4026"))
        c.dots([(ex + 1, -5) if ex < 0 else (ex, -5)], PUPIL)
        c.dots([(ex, -5) if ex < 0 else (ex + 1, -5)], raw("#ffffff"))
        c.dots([(ex, -3), (ex + 1, -3)], (SKIN, 2))
    c.dots([(0, -1), (1, 0)], (SKIN, 2))
    c.dots([(-1, 1), (0, 1), (1, 1)], (SKIN, 3))
    c.dots([(-3, 3), (-2, 4), (-1, 4), (0, 4), (1, 4), (2, 3)], raw("#c46a60"))
    c.dots([(-7, 0), (-6, 0), (5, 0), (6, 0)], raw("#f2a08c"))
    c.outline(width=1)
    return c


# =====================================================================================
# Philas: long straight black hair, a beige zip hoodie open over a light grey tee,
# black leggings and navy slip-ons with white soles.
# =====================================================================================

PHILAS = {
    "skin": ["#f6cba8", "#dba07c", "#c4825f", "#a3654a", "#7a4838"],
    "hair": ["#5a5668", "#3a3746", "#26242f", "#1a1820", "#100f14"],
    "beige": ["#ecdccf", "#cfb39f", "#b29581", "#937764", "#705949"],
    "tee": ["#eeedf2", "#cfced6", "#b2b1bb", "#93929e"],
    "legging": ["#5e5a68", "#403d49", "#312f39", "#25232c", "#1a1920"],
    "shoe": ["#56679c", "#33406a", "#262f50", "#1b2139"],
    "sole": ["#ffffff", "#e9e9ef", "#c2c2ce", "#9a9aaa"],
}
BEIGE, TEE, LEGGING = "beige", "tee", "legging"


def philas_head_base():
    c = Canvas(40, 68, PHILAS)
    skull(c, nose="kid")
    # Long straight hair: it covers the ear and falls down her back past the shoulders.
    c.poly([(10.4, -7.4), (11.4, -10.2), (8.6, -13.6), (3.4, -15.2), (-3.2, -15.2), (-9.2, -12.8), (-12.8, -7.4),
            (-13.8, 0), (-13.8, 8), (-14.4, 16), (-14.8, 24), (-13.4, 28.6), (-10.6, 26.8), (-8.4, 29.2),
            (-6.4, 25.6), (-4.6, 26.2), (-3.4, 18), (-1.8, 10.6), (-0.4, 5), (0.4, -0.6), (1.6, -4.6),
            (4.6, -7.2), (7.6, -6.8)], ("hair", 2))
    hair = c.region(["hair"])
    c.band(hair, SHADOW_DIR, 4, +1)
    c.band(hair, SHADOW_DIR, 1, +1)
    c.band(hair, (0.5, -0.85), 2, -1)
    # Long strands, and the glossy sheen black hair gets.
    strands(c, [(-6, -10, -9, 6), (-9, 8, -10, 22), (-3, -12, -5, 2), (-4, 6, -6, 20), (-11, -2, -12, 14),
                (-1, -6, -2, 8)], 3)
    strands(c, [(-6, -13, 1, -14), (3, -14, 7, -12), (-10, -8, -8, -11)], 0)
    strands(c, [(-11, 2, -11, 8), (-8, 12, -8, 16)], 1)
    # A thin, arched brow under the side-swept fringe.
    c.dots([(6, -6), (7, -7), (8, -7), (9, -7), (10, -6)], ("hair", 3))
    return c


def philas_faces():
    return make_faces(philas_head_base(),
                      Face(iris="#4a2e1e", brow="#1a1820", angry_brow="#100f14", lip="#b8485a", lashes=True))


def philas_torso():
    c = Canvas(40, 48, PHILAS)
    # Leggings: the waist and seat under the hoodie.
    c.poly([(-10.5, 8), (10.5, 8), (11, 19.5), (-11, 19.5)], (LEGGING, 1))
    # The grey tee, seen at the front where the hoodie hangs open.
    c.poly([(0, -18.5), (8, -18.5), (11, -15), (12.6, -9), (12.4, -3), (11.6, 2), (11.8, 9), (0, 9)], (TEE, 1))
    tee = c.region([TEE])
    c.band(tee, SHADOW_DIR, 3, +1)
    c.band(tee, (0.6, -0.8), 1, -1)
    c.dots([(11, -2), (10, -1), (9, -1)], (TEE, 3), only=[TEE])   # under the bust
    c.line(4, 8, 11, 8, (TEE, 3), only=[TEE])
    # The hood behind the neck.
    c.poly([(-2, -18), (-6, -23), (-12, -22.5), (-15, -17.5), (-14.5, -12), (-11, -9), (-8, -15)], (BEIGE, 1))
    # The open zip hoodie: its front edge hangs a little loose.
    c.poly([(-8.5, -18.5), (6, -18.5), (7.6, -12), (8.4, -2), (9.4, 7), (9.6, 12.5), (-12.4, 12.5),
            (-12.8, 7), (-12.6, 0), (-13, -9), (-11.5, -15.5)], (BEIGE, 1))
    beige = c.region([BEIGE])
    c.band(beige, SHADOW_DIR, 6, +1)
    c.band(beige, SHADOW_DIR, 2, +1)
    c.band(beige, (0.6, -0.8), 2, -1)
    c.poly([(-3, -19), (-6, -21.5), (-10, -20.5), (-11, -17), (-7, -16)], (BEIGE, 4))   # inside the hood
    c.dots([(-7, -22), (-8, -22), (-9, -22), (-11, -21), (-12, -20)], (BEIGE, 0))
    # Zip edge with its teeth, a drawstring, a pocket and the ribbed hem.
    for y in range(-18, 12):
        x = round(6 + (y + 18) * 3.4 / 30)
        c.set(x, y, (BEIGE, 4))
        if y % 2 == 0:
            c.set(x - 1, y, raw("#d8d8dc"), only=[BEIGE])
    c.line(5, -16, 6, -7, (BEIGE, 0))
    c.dots([(6, -6), (6, -5)], (BEIGE, 3))
    c.line(-2, 1, 6, 1, (BEIGE, 3), only=[BEIGE])
    c.line(-2, 2, 6, 2, (BEIGE, 0), only=[BEIGE])
    c.line(-12, 7, 9, 7, (BEIGE, 3), inside=True, only=[BEIGE])
    ribbing(c, -13, 10, 8, 13, ramp=BEIGE)
    # A soft fold at the small of the back.
    c.dots([(-9, 2), (-8, 3), (-7, 3)], (BEIGE, 3), only=[BEIGE])
    # Leggings: shadow under the hem and a subtle sheen.
    leg = c.region([LEGGING])
    c.band(leg, SHADOW_DIR, 4, +1)
    c.band(leg, (0, -1), 2, +1)
    c.line(6, 14, 9, 17, (LEGGING, 0), only=[LEGGING])
    c.outline()
    return c


def philas_upper_arm():
    c = Canvas(14, 28, PHILAS)
    c.poly([(-3.4, -12), (3.4, -12), (4.6, -8), (4.6, 9), (3.2, 12), (-3.2, 12), (-4.6, 9), (-4.6, -8)], (BEIGE, 1))
    c.shade([BEIGE], shadow=3, light=1)
    c.dots([(2, 2), (1, 3), (0, 3)], (BEIGE, 3), only=[BEIGE])
    c.dots([(-1, -6), (-2, -5)], (BEIGE, 0), only=[BEIGE])
    c.outline()
    return c


def philas_thigh():
    c = Canvas(16, 28, PHILAS)
    c.poly([(-5, -12), (5.4, -12), (5, 10), (3.6, 12), (-3.6, 12), (-5, 10)], (LEGGING, 1))
    c.shade([LEGGING], shadow=4, light=1)
    c.line(3, -9, 3, 8, (LEGGING, 0), only=[LEGGING])            # sheen down the front
    c.line(-2, -11, -2, 11, (LEGGING, 2), only=[LEGGING])        # seam
    c.outline()
    return c


def philas_shin():
    c = Canvas(28, 34, PHILAS)
    # Leggings, tapering to the ankle; a little bare ankle above the shoe.
    c.poly([(-4.8, -12), (4.8, -12), (4, 3), (-4, 3)], (LEGGING, 1))
    c.shade([LEGGING], shadow=4, light=1)
    c.line(2, -10, 2, 1, (LEGGING, 0), only=[LEGGING])
    c.line(-2, -11, -2, 2, (LEGGING, 2), only=[LEGGING])
    c.poly([(-3.8, 2.6), (3.8, 2.6), (3.8, 7), (-3.8, 7)], (SKIN, 1))
    c.dots([(-3, 5), (-2, 5)], (SKIN, 2))                        # ankle bone
    c.line(-3, 3, 3, 3, (SKIN, 2))
    # A low navy slip-on: elastic gore, a stitched toe and a white rubber sole.
    c.poly([(-6, 5.4), (2, 5.4), (7.6, 8), (11, 10.4), (11.4, 13), (-6, 13)], ("shoe", 1))
    c.shade(["shoe"], shadow=2, light=1)
    c.line(-5, 6, 2, 6, ("shoe", 0))                              # padded collar
    c.dots([(0, 7), (0, 8), (1, 7), (1, 8)], ("shoe", 3))          # elastic gore
    c.dots([(4, 8), (5, 9), (6, 10), (7, 10)], ("shoe", 2))        # toe stitching
    c.dots([(9, 10), (10, 11)], ("shoe", 0))
    c.poly([(-6, 12.4), (11.6, 12.4), (11.4, 15), (-6, 15)], ("sole", 1))
    c.line(-5, 14, 11, 14, ("sole", 2))
    c.line(-5, 13, 11, 13, ("sole", 0))
    c.outline()
    return c


def philas_portrait():
    c = Canvas(64, 58, PHILAS)
    front_shadow = (0.6, 0.8)
    # Long hair behind her head and shoulders.
    c.poly([(-14, -8), (-12, -17), (0, -21), (12, -17), (14, -8), (16.5, 22), (-16.5, 22)], ("hair", 2))
    # The hoodie's shoulders, open over the grey tee.
    c.poly([(-24, 29), (-22, 13.5), (-15, 9.5), (-6, 8), (6, 8), (15, 9.5), (22, 13.5), (24, 29)], (BEIGE, 1))
    hoodie = c.region([BEIGE]) | {(x, y) for x in range(-24, 25) for y in range(29, 34)}
    c.band(hoodie, front_shadow, 4, +1)
    c.band(hoodie, (-0.6, -0.8), 1, -1)
    c.dots([(-17, 14), (-17, 15), (-16, 16), (16, 14), (16, 15), (15, 16)], (BEIGE, 3))
    c.poly([(-7.5, 8), (7.5, 8), (5.5, 29), (-5.5, 29)], (TEE, 1))
    tee = c.region([TEE]) | {(x, y) for x in range(-8, 9) for y in range(29, 34)}
    c.band(tee, front_shadow, 2, +1)
    c.rect(-5, 2, 5, 10, (SKIN, 2))
    c.ellipse(0, 8.4, 4.6, 2.2, (SKIN, 2))
    c.dots([(x, 11) for x in range(-4, 5)] + [(-5, 10), (5, 10)], (TEE, 3))   # crew neck
    for side in (-1, 1):                                                      # zip edges and drawstrings
        c.line(side * 8, 8, side * 6, 29, (BEIGE, 4))
        c.line(side * 9, 9, side * 9, 16, (BEIGE, 0))
    # Hair falling over the front of her shoulders.
    c.poly([(-16.5, 24), (-14.5, 2), (-10, 6), (-10.5, 25)], ("hair", 2))
    c.poly([(16.5, 24), (14.5, 2), (10, 6), (10.5, 25)], ("hair", 2))
    # Head.
    c.ellipse(0, -6, 10, 11.4, (SKIN, 1))
    c.poly([(-9.4, -4), (9.4, -4), (8.6, 1), (5.8, 5), (2, 6.6), (-2, 6.6), (-5.8, 5), (-8.6, 1)], (SKIN, 1))
    head = {(x, y) for (x, y) in c.region([SKIN]) if y < 8 and abs(x) <= 9.5 or y < -2 and abs(x) <= 10}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    # A centre-parted fringe sweeping to the sides and down past the cheeks.
    c.poly([(-11, 4), (-12, -10), (-8, -16.5), (0, -18.5), (8, -16.5), (12, -10), (11, 4), (9, -6),
            (6, -12), (1, -14), (0, -15.5), (-1, -14), (-6, -12), (-9, -6)], ("hair", 2))
    hair = c.region(["hair"])
    c.band(hair, front_shadow, 2, +1)
    c.band(hair, (-0.6, -0.8), 1, -1)
    strands(c, [(-5, -16, -9, -6), (5, -16, 9, -6), (-13, -4, -14, 16), (13, -4, 14, 16)], 3)
    strands(c, [(-7, -15, -3, -17), (3, -17, 7, -15)], 0)
    # Brows, eyes with lashes, nose, a wide smile with teeth, cheeks.
    for ex in (-5, 4):
        c.dots([(ex - 1, -8), (ex, -9), (ex + 1, -9), (ex + 2, -8)], ("hair", 3))
        c.dots([(ex - 1, -6), (ex, -6), (ex + 1, -6), (ex + 2, -6)], INK)
        c.dots([(ex - 2, -7) if ex < 0 else (ex + 3, -7)], INK)
        c.dots([(ex - 1, -5), (ex + 2, -5)], EYE_WHITE)
        c.dots([(ex, -5), (ex + 1, -5), (ex, -4), (ex + 1, -4)], raw("#4a2e1e"))
        c.dots([(ex + 1, -5) if ex < 0 else (ex, -5)], PUPIL)
        c.dots([(ex - 1, -4), (ex + 2, -4)], EYE_WHITE)
    c.dots([(0, -2), (1, -1)], (SKIN, 2))
    c.dots([(-1, 0), (0, 0), (1, 0)], (SKIN, 3))
    c.dots([(-4, 2), (4, 2)], raw("#b8485a"))
    c.rect(-3, 2, 4, 3, TEETH)
    c.dots([(-3, 3), (3, 3), (-2, 4), (2, 4)], raw("#b8485a"))
    c.dots([(-2, 3), (-1, 3), (0, 3), (1, 3), (2, 3)], MOUTH_DARK)
    c.dots([(-1, 4), (0, 4), (1, 4)], raw("#b8485a"))
    c.dots([(-7, -1), (-6, -1), (6, -1), (7, -1)], raw("#f2a08c"))
    c.outline(width=1)
    return c


# =====================================================================================
# Grandma Ans: copper-red hair pinned up in a bun, round glasses, an olive knit sweater.
# Only her portrait is pixelled; in game she is drawn by the 3D puppet.
# =====================================================================================

GRANDMA = {
    "skin": ["#fde0c8", "#f2c8a8", "#dca584", "#bd8466", "#8f5c48"],
    "hair": ["#f58a4e", "#e0602e", "#c4441e", "#962f16", "#6a1f10"],
    "knit": ["#a8b870", "#8a9c52", "#748640", "#5c6c32", "#445026"],
}
OLIVE = "knit"


def grandma_portrait():
    c = Canvas(64, 58, GRANDMA)
    front_shadow = (0.6, 0.8)
    # The bun on top, a little to her right, with a hairpin through it.
    c.ellipse(5, -19, 7, 5.5, ("hair", 1))
    c.line(10, -27, 0, -15, raw("#9a9aa8"))
    c.dots([(10, -27), (11, -27), (10, -28), (11, -28)], raw("#d8d8e0"))
    # A soft, round olive sweater with a ribbed crew neck.
    c.poly([(-25, 29), (-24, 15), (-17, 10), (-7, 8.5), (7, 8.5), (17, 10), (24, 15), (25, 29)], (OLIVE, 1))
    sweater = c.region([OLIVE]) | {(x, y) for x in range(-25, 26) for y in range(29, 34)}
    c.band(sweater, front_shadow, 4, +1)
    c.band(sweater, (-0.6, -0.8), 1, -1)
    knit_texture(c, -25, 26, 14, 30)
    c.rect(-5, 2, 5, 10, (SKIN, 2))
    c.ellipse(0, 8.6, 5, 2.2, (SKIN, 2))
    c.poly([(-8, 8.5), (8, 8.5), (7, 12.5), (0, 13.5), (-7, 12.5)], (OLIVE, 2))
    c.ellipse(0, 9.5, 5.5, 2.2, (SKIN, 2))
    ribbing(c, -8, 9, 9, 14)
    # Ears with a few loose wisps of hair below them.
    for side in (-1, 1):
        c.ellipse(side * 10, -3, 2, 3, (SKIN, 2))
    # Head: a round, soft face.
    c.ellipse(0, -5, 10, 11, (SKIN, 1))
    c.poly([(-9.6, -4), (9.6, -4), (9, 1), (6, 5), (2, 6.6), (-2, 6.6), (-6, 5), (-9, 1)], (SKIN, 1))
    head = {(x, y) for (x, y) in c.region([SKIN]) if y < 8 and abs(x) <= 9.5 or y < -2 and abs(x) <= 10}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    # Hair swept up from a middle part into big soft waves over the temples.
    c.poly([(-11.5, -1), (-12, -9), (-9, -15), (-3, -17.5), (3, -17.5), (9, -15), (12, -9), (11.5, -1),
            (9.5, -7), (6, -11), (1, -12), (0, -14), (-1, -12), (-6, -11), (-9.5, -7)], ("hair", 1))
    hair = c.region(["hair"])
    c.band(hair, front_shadow, 2, +1)
    c.band(hair, (-0.6, -0.8), 1, -1)
    strands(c, [(-3, -16, -9, -9), (3, -16, 9, -9), (-6, -14, -11, -4), (6, -14, 11, -4),
                (2, -22, 8, -17)], 3)
    strands(c, [(-2, -15, -6, -13), (2, -15, 6, -13), (1, -23, 6, -21)], 0)
    c.dots([(-11, 1), (-11, 2), (-12, 3), (11, 1), (11, 2), (12, 3)], ("hair", 2))
    # Brows, then kind brown eyes behind big round wire glasses.
    for ex in (-5, 4):
        c.dots([(ex - 1, -9), (ex, -10), (ex + 1, -10), (ex + 2, -9)], ("hair", 3))
    for cx in (-4, 4):
        c.dots([(cx - 1, -6), (cx, -6), (cx + 1, -6)], INK)
        c.dots([(cx - 1, -5), (cx + 1, -5)], EYE_WHITE)
        c.dots([(cx, -5), (cx, -4)], raw("#5a3422"))
        c.dots([(cx, -5)], PUPIL)
        for k in range(32):
            a = k / 32 * math.tau
            c.set(int(round(cx + math.cos(a) * 3.6)), int(round(-4.5 + math.sin(a) * 3.1)), raw("#5e5a68"))
        c.set(cx - 2, -6, raw("#ffffff"))          # a glint on each lens
    c.dots([(-1, -6), (0, -6), (1, -6)], raw("#5e5a68"))       # bridge
    c.dots([(-9, -6), (9, -6)], raw("#5e5a68"))                # arms
    # Nose, laugh lines, rosy cheeks, a warm closed smile.
    c.dots([(0, -1), (0, 0)], (SKIN, 2))
    c.dots([(-1, 1), (0, 1), (1, 1)], (SKIN, 3))
    c.dots([(-5, 2), (-5, 3), (5, 2), (5, 3)], (SKIN, 2))
    c.dots([(-8, 1), (-7, 1), (7, 1), (8, 1), (-7, 2), (7, 2)], raw("#f2988a"))
    c.dots([(-3, 3), (3, 3)], raw("#a8484e"))
    c.dots([(-2, 4), (-1, 4), (0, 4), (1, 4), (2, 4)], raw("#a8484e"))
    c.outline(width=1)
    return c


# =====================================================================================
# Grandpa Jan: bald on top with a grey fringe, a short grey beard, round glasses and a navy
# knit sweater. Only his portrait is pixelled; in game he is drawn by the 3D puppet.
# =====================================================================================

JAN = {
    "skin": ["#fde2cc", "#f4c6a4", "#dea886", "#bf8868", "#8f5e48"],
    "hair": ["#e2ddd2", "#c6bfb2", "#a69e90", "#827a6e", "#5e574e"],
    "knit": ["#4f6290", "#3a4c78", "#2e3e66", "#243152", "#1a2440"],
}


def jan_portrait():
    c = Canvas(64, 58, JAN)
    front_shadow = (0.6, 0.8)
    # A broad navy sweater over round shoulders, with a ribbed crew neck.
    c.poly([(-27, 29), (-26, 15), (-18, 10), (-7, 8.5), (7, 8.5), (18, 10), (26, 15), (27, 29)], (KNIT, 1))
    sweater = c.region([KNIT]) | {(x, y) for x in range(-27, 28) for y in range(29, 34)}
    c.band(sweater, front_shadow, 4, +1)
    c.band(sweater, (-0.6, -0.8), 1, -1)
    knit_texture(c, -27, 28, 14, 30)
    c.rect(-5, 2, 5, 10, (SKIN, 2))
    c.poly([(-8, 8.5), (8, 8.5), (7, 12.5), (0, 13.5), (-7, 12.5)], (KNIT, 2))
    c.ellipse(0, 9.5, 5.5, 2.2, (SKIN, 2))
    ribbing(c, -8, 9, 9, 14)
    # Big ears, then a broad head with a shiny bald dome.
    for side in (-1, 1):
        c.ellipse(side * 11, -3, 2.5, 3.5, (SKIN, 2))
    c.ellipse(0, -5, 10.5, 12, (SKIN, 1))
    c.poly([(-10, -4), (10, -4), (9.5, 1), (6, 5), (2, 6.6), (-2, 6.6), (-6, 5), (-9.5, 1)], (SKIN, 1))
    head = {(x, y) for (x, y) in c.region([SKIN]) if y < 8 and abs(x) <= 10 or y < -2 and abs(x) <= 10.5}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    c.dots([(-4, -15), (-3, -15), (-2, -15), (-5, -14), (-4, -14)], (SKIN, 0))     # the shine
    c.dots([(-4, -12), (-3, -12), (-2, -12), (-1, -12), (1, -12), (2, -12), (3, -12)], (SKIN, 2))   # wrinkles
    c.dots([(-2, -10), (-1, -10), (0, -10), (1, -10), (2, -10)], (SKIN, 2))
    # The grey fringe puffing out over the ears, round the back of the head.
    for side in (-1, 1):
        c.poly([(side * 8.5, -13), (side * 11.5, -11), (side * 12.5, -6), (side * 12, -1), (side * 10, -2),
                (side * 9.5, -7), (side * 8.5, -10)], ("hair", 1))
    hair = c.region(["hair"])
    c.band(hair, front_shadow, 1, +1)
    strands(c, [(-10, -11, -12, -5), (10, -11, 12, -5)], 2)
    strands(c, [(-9, -12, -11, -9), (9, -12, 11, -9)], 0)
    # Bushy grey brows, kind blue-grey eyes behind round glasses.
    for ex in (-5, 4):
        c.dots([(ex - 1, -9), (ex, -10), (ex + 1, -10), (ex + 2, -9), (ex, -9)], ("hair", 2))
    for cx in (-4, 4):
        c.dots([(cx - 1, -6), (cx, -6), (cx + 1, -6)], INK)
        c.dots([(cx - 1, -5), (cx + 1, -5)], EYE_WHITE)
        c.dots([(cx, -5), (cx, -4)], raw("#546a80"))
        c.dots([(cx, -5)], PUPIL)
        for k in range(32):
            a = k / 32 * math.tau
            c.set(int(round(cx + math.cos(a) * 3.6)), int(round(-4.5 + math.sin(a) * 3.1)), raw("#3e3a44"))
        c.set(cx - 2, -6, raw("#ffffff"))
    c.dots([(-1, -6), (0, -6), (1, -6)], raw("#3e3a44"))
    c.dots([(-10, -6), (-9, -6), (9, -6), (10, -6)], raw("#3e3a44"))
    # A round nose, then the short grey beard round the jaw and a moustache over a smile.
    c.dots([(-1, -1), (0, -1), (1, -1), (-1, 0), (0, 0), (1, 0)], (SKIN, 2))
    c.dots([(-1, 1), (0, 1), (1, 1)], (SKIN, 3))
    c.poly([(-10.5, -2), (-9.5, 3), (-6, 7.5), (-2, 9), (2, 9), (6, 7.5), (9.5, 3), (10.5, -2), (8, 0), (5, 2.5),
            (-5, 2.5), (-8, 0)], ("hair", 1))
    c.poly([(-5, 2.5), (-1, 1.5), (1, 1.5), (5, 2.5), (3, 3.5), (-3, 3.5)], ("hair", 0))
    beard = {(x, y) for (x, y) in c.region(["hair"]) if y > -3}
    c.band(beard, front_shadow, 2, +1)
    for x, y in [(-6, 5), (-3, 7), (3, 7), (6, 5), (0, 7), (-8, 2), (8, 2)]:
        c.set(x, y, ("hair", 3))
    c.dots([(-2, 4), (-1, 5), (0, 5), (1, 5), (2, 4)], raw("#8a4048"))
    c.dots([(-7, 0), (7, 0)], raw("#f2988a"))
    c.outline(width=1)
    return c


# =====================================================================================
# Ivar: Kai's friend. A blonde buzz cut, green eyes, a green raglan tee with navy sleeves and a
# yellow stripe across the chest. Only his portrait is pixelled; in game he is drawn by the 3D puppet.
# =====================================================================================

IVAR = {
    "skin": ["#ffe6d2", "#f8cdb0", "#e6ab8a", "#c98a6c", "#985e4c"],
    "hair": ["#fbf0c4", "#ead9a0", "#d6c07e", "#b49e60", "#8a7646"],
    "tee": ["#8fc26e", "#6ea54f", "#5a8f40", "#477633", "#365c27"],
    "navy": ["#4d5f8c", "#36466e", "#2a385a", "#1f2a46", "#161e34"],
    "stripe": ["#f2dc84", "#dcc062", "#bfa24a"],
}


def ivar_portrait():
    c = Canvas(64, 58, IVAR)
    front_shadow = (0.6, 0.8)
    # The tee: green body, navy raglan sleeves running up over the shoulders to a navy collar.
    c.poly([(-23, 29), (-21, 14), (-14, 9.5), (-6, 8), (6, 8), (14, 9.5), (21, 14), (23, 29)], ("tee", 1))
    for side in (-1, 1):
        c.poly([(side * 23, 29), (side * 21, 14), (side * 14, 9.5), (side * 6, 8), (side * 8, 12), (side * 15, 22),
                (side * 16, 29)], ("navy", 1))
    tee = c.region(["tee", "navy"]) | {(x, y) for x in range(-23, 24) for y in range(29, 34)}
    c.band(tee, front_shadow, 4, +1)
    c.band(tee, (-0.6, -0.8), 1, -1)
    c.rect(-16, 18, 17, 21, ("stripe", 0), only=["tee"])     # the stripe across the chest
    c.rect(-16, 20, 17, 21, ("stripe", 2), only=["tee"])
    for x in (8, 10, 12):                                     # its little diagonal hatch
        c.dots([(x + 1, 18), (x, 19)], ("tee", 2))
    c.rect(-5, 2, 5, 10, ("skin", 2))
    c.ellipse(0, 8.8, 6.4, 2.4, ("navy", 2))                  # the collar
    c.ellipse(0, 8.4, 4.8, 1.6, ("skin", 3))
    # Ears, a round kid's head, then the short buzz cut hugging the top.
    for side in (-1, 1):
        c.ellipse(side * 10.2, -3.5, 2.2, 3.0, ("skin", 2))
        c.dots([(side * 10 - (1 if side > 0 else 0), y) for y in (-4, -3)], ("skin", 3))
    c.ellipse(0, -6, 10.2, 11.4, ("skin", 1))
    c.poly([(-9.6, -4), (9.6, -4), (8.8, 1), (6, 5), (2.2, 6.6), (-2.2, 6.6), (-6, 5), (-8.8, 1)], ("skin", 1))
    head = {(x, y) for (x, y) in c.region(["skin"]) if y < 8 and abs(x) <= 9.5 or y < -2 and abs(x) <= 10}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    c.poly([(-10.6, -4), (-11, -10), (-8.5, -15.5), (-4, -18.2), (0, -18.8), (4, -18.2), (8.5, -15.5), (11, -10),
            (10.6, -4), (9.6, -7.5), (8, -11), (4, -12.2), (0, -12.5), (-4, -12.2), (-8, -11), (-9.6, -7.5)], ("hair", 1))
    hair = c.region(["hair"])
    c.band(hair, front_shadow, 2, +1)
    c.band(hair, (-0.6, -0.8), 1, -1)
    for x, y in [(-6, -16), (-2, -17), (3, -16), (6, -14), (-8, -13), (0, -14), (-4, -14), (8, -12)]:
        c.set(x, y, ("hair", 0), only=["hair"])                # the clipped, sparkly texture
    for x, y in [(-5, -13), (2, -13), (5, -15), (-1, -15), (9, -9), (-9, -9)]:
        c.set(x, y, ("hair", 3), only=["hair"])
    # Light brows, big green eyes, a button nose, a cheeky smile.
    for ex in (-5, 4):
        c.dots([(ex - 1, -9), (ex, -10), (ex + 1, -10), (ex + 2, -9)], ("hair", 3))
        c.dots([(ex - 1, -7), (ex, -7), (ex + 1, -7), (ex + 2, -7)], INK)
        c.dots([(ex - 1, -6), (ex + 2, -6), (ex - 1, -5), (ex + 2, -5)], EYE_WHITE)
        c.dots([(ex, -6), (ex + 1, -6), (ex, -5), (ex + 1, -5), (ex, -4), (ex + 1, -4)], raw("#3f9a5a"))
        c.dots([(ex + 1, -5) if ex < 0 else (ex, -5)], PUPIL)
        c.dots([(ex, -6) if ex < 0 else (ex + 1, -6)], raw("#ffffff"))
    c.dots([(0, -1), (1, 0)], ("skin", 2))
    c.dots([(-1, 1), (0, 1), (1, 1)], ("skin", 3))
    c.dots([(-3, 3), (-2, 4), (-1, 4), (0, 4), (1, 4), (2, 4), (3, 3)], raw("#c46a60"))
    c.dots([(-7, 0), (-6, 0), (6, 0), (7, 0)], raw("#f4a490"))
    c.outline(width=1)
    return c


# =====================================================================================
# Janna: copper-red hair in a high ponytail with a red scrunchie, green eyes, red lips and a rose-pink dress
# with a white round collar. Only her portrait is pixelled; in game she is drawn by the 3D puppet.
# =====================================================================================

JANNA = {
    "skin": ["#ffe8d8", "#f9d1b7", "#e8b094", "#c98e74", "#9a6450"],
    "hair": ["#f08a52", "#cf5426", "#b2421c", "#8a3016", "#62210e"],
    "dress": ["#f68aa2", "#e35473", "#c83e5e", "#a22f4a", "#7a2238"],
    "collar": ["#ffffff", "#faf2ee", "#e2d8d6", "#c4b8b8"],
}


def janna_portrait():
    c = Canvas(64, 58, JANNA)
    front_shadow = (0.6, 0.8)
    # The ponytail swinging out behind her head, to her left.
    c.poly([(7, -15), (13, -19), (18, -16), (20, -9), (19.5, 0), (17, 8), (15, 2), (14, -6), (11, -11)], ("hair", 2))
    # The dress: rose-pink with puffed sleeves and a white round (Peter Pan) collar.
    c.poly([(-23, 29), (-21, 14), (-14, 9.5), (-6, 8), (6, 8), (14, 9.5), (21, 14), (23, 29)], ("dress", 1))
    for side in (-1, 1):
        c.ellipse(side * 18, 15, 5.5, 6, ("dress", 0))
    dress = c.region(["dress"]) | {(x, y) for x in range(-23, 24) for y in range(29, 34)}
    c.band(dress, front_shadow, 4, +1)
    c.band(dress, (-0.6, -0.8), 1, -1)
    for side in (-1, 1):                                      # the gathers at the top of the puff sleeves
        c.dots([(side * 16, 11), (side * 18, 10), (side * 20, 11)], ("dress", 3))
    c.rect(-5, 2, 5, 10, ("skin", 2))
    c.ellipse(0, 8.4, 4.6, 2.2, ("skin", 2))
    for side in (-1, 1):                                      # the collar's two rounded flaps
        c.ellipse(side * 4.2, 11, 4.6, 2.8, ("collar", 1))
        c.dots([(side * 4 + k, 13) for k in (-2, -1, 0, 1)], ("collar", 3))
    c.dots([(0, 10), (0, 11)], ("collar", 3))
    # Ears with little gold studs, then the head.
    for side in (-1, 1):
        c.ellipse(side * 10, -3.5, 2, 3, ("skin", 2))
        c.dots([(side * 10, -1)], raw("#f2c94c"))
    c.ellipse(0, -6, 10, 11.4, ("skin", 1))
    c.poly([(-9.4, -4), (9.4, -4), (8.6, 1), (5.8, 5), (2, 6.6), (-2, 6.6), (-5.8, 5), (-8.6, 1)], ("skin", 1))
    head = {(x, y) for (x, y) in c.region(["skin"]) if y < 8 and abs(x) <= 9.5 or y < -2 and abs(x) <= 10}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    # Hair swept back from a side-parted fringe, up into the tie.
    c.poly([(-10.6, -2), (-11.4, -10), (-8, -16), (-2, -18.6), (4, -18.6), (9, -16), (11.4, -10), (10.6, -2),
            (9.4, -7), (6, -11.5), (0, -13), (-3, -11), (-7, -10.5), (-9.4, -6)], ("hair", 1))
    hair = c.region(["hair"])
    c.band(hair, front_shadow, 2, +1)
    c.band(hair, (-0.6, -0.8), 1, -1)
    strands(c, [(-6, -16, -10, -6), (1, -17, 8, -12), (14, -12, 17, 4)], 3)
    strands(c, [(-4, -16, 2, -17), (15, -16, 18, -9)], 0)
    c.ellipse(11.5, -15, 2.6, 2.6, raw("#e0344a"))            # the red scrunchie
    c.dots([(10, -16), (11, -17)], raw("#ff7a8a"))
    # Brows, green eyes with lashes, a small nose, red lips in a smile, rosy cheeks.
    for ex in (-5, 4):
        c.dots([(ex - 1, -9), (ex, -10), (ex + 1, -10), (ex + 2, -9)], ("hair", 3))
        c.dots([(ex - 1, -7), (ex, -7), (ex + 1, -7), (ex + 2, -7)], INK)
        c.dots([(ex - 2, -8) if ex < 0 else (ex + 3, -8)], INK)
        c.dots([(ex - 1, -6), (ex + 2, -6), (ex - 1, -5), (ex + 2, -5)], EYE_WHITE)
        c.dots([(ex, -6), (ex + 1, -6), (ex, -5), (ex + 1, -5), (ex, -4), (ex + 1, -4)], raw("#3f7f58"))
        c.dots([(ex + 1, -5) if ex < 0 else (ex, -5)], PUPIL)
        c.dots([(ex, -6) if ex < 0 else (ex + 1, -6)], raw("#ffffff"))
    c.dots([(0, -2), (1, -1)], ("skin", 2))
    c.dots([(-1, 0), (0, 0), (1, 0)], ("skin", 3))
    c.dots([(-3, 2), (3, 2)], raw("#b8485a"))
    c.dots([(-2, 3), (-1, 3), (0, 3), (1, 3), (2, 3)], raw("#c4405a"))
    c.dots([(-1, 4), (0, 4), (1, 4)], raw("#9a3046"))
    c.dots([(-7, -1), (-6, -1), (6, -1), (7, -1)], raw("#f4a0a0"))
    c.outline(width=1)
    return c


# =====================================================================================
# Johan: short blond hair combed over, receding at the temples, blue eyes, a navy zip jacket worn open over a
# grey tee, and his magic wand. Only his portrait is pixelled; in game he is drawn by the 3D puppet.
# =====================================================================================

JOHAN = {
    "skin": ["#ffe4d0", "#f4c9ac", "#e2a888", "#c4886a", "#946050"],
    "hair": ["#f6e4a8", "#dcbf72", "#c2a258", "#9e8244", "#76602e"],
    "navy": ["#4a6090", "#2c4070", "#23345c", "#1a2848", "#121c34"],
    "tee": ["#c8c8cc", "#a0a0a4", "#88888e", "#6e6e74"],
}


def johan_portrait():
    c = Canvas(64, 58, JOHAN)
    front_shadow = (0.6, 0.8)
    # The jacket: navy, worn open over a grey tee, with a turn-down collar.
    c.poly([(-25, 29), (-24, 15), (-16, 10), (-7, 8.5), (7, 8.5), (16, 10), (24, 15), (25, 29)], ("navy", 1))
    c.poly([(-7, 8.5), (7, 8.5), (5, 29), (-5, 29)], ("tee", 1))
    jacket = c.region(["navy", "tee"]) | {(x, y) for x in range(-25, 26) for y in range(29, 34)}
    c.band(jacket, front_shadow, 4, +1)
    c.band(jacket, (-0.6, -0.8), 1, -1)
    for side in (-1, 1):                                      # the open zip edges
        c.dots([(side * (6 - (y - 9) // 10), y) for y in range(10, 34)], ("navy", 3))
        c.dots([(side * (7 - (y - 9) // 10), y) for y in range(12, 34, 3)], ("navy", 0))
    c.rect(-5, 2, 5, 10, ("skin", 2))
    c.ellipse(0, 9.2, 5.4, 2.0, ("tee", 2))                   # the tee's crew neck
    c.ellipse(0, 8.6, 4.4, 1.6, ("skin", 3))
    for side in (-1, 1):                                      # the collar points, turned down
        c.poly([(side * 5, 7), (side * 12, 8.5), (side * 10, 13), (side * 6, 14)], ("navy", 0))
        c.dots([(side * 9, 12), (side * 8, 13)], ("navy", 2))
    # Ears, the head, then short hair combed over, pulled back at the temples.
    for side in (-1, 1):
        c.ellipse(side * 10.6, -3.5, 2.3, 3.2, ("skin", 2))
        c.dots([(side * 10 - (1 if side > 0 else 0), y) for y in (-4, -3)], ("skin", 3))
    c.ellipse(0, -6, 10.3, 11.6, ("skin", 1))
    c.poly([(-9.8, -4), (9.8, -4), (9, 1), (6, 5.4), (2.2, 7), (-2.2, 7), (-6, 5.4), (-9, 1)], ("skin", 1))
    head = {(x, y) for (x, y) in c.region(["skin"]) if y < 8 and abs(x) <= 9.8 or y < -2 and abs(x) <= 10.3}
    c.band(head, front_shadow, 3, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    c.poly([(-10.8, -4), (-11, -10), (-8.5, -15.5), (-4, -18.6), (1, -19), (5, -18), (9, -15), (11, -10), (10.8, -4),
            (9.8, -8), (8, -13), (5, -13.4), (2, -12.6), (-2, -13.2), (-6, -12.6), (-8, -13), (-9.8, -8)], ("hair", 1))
    hair = c.region(["hair"])
    c.band(hair, front_shadow, 2, +1)
    c.band(hair, (-0.6, -0.8), 1, -1)
    strands(c, [(-7, -15, 1, -17), (-2, -14, 6, -16), (3, -14, 8, -14)], 0)
    strands(c, [(-8, -12, -4, -14), (6, -12, 9, -10)], 3)
    c.dots([(-1, -12), (0, -12), (1, -12)], ("skin", 2))      # a forehead line
    # Light brows, friendly blue eyes with smile lines, a straight nose, a warm half-smile.
    for ex in (-5, 4):
        c.dots([(ex - 1, -9), (ex, -10), (ex + 1, -10), (ex + 2, -9)], ("hair", 3))
        c.dots([(ex - 1, -7), (ex, -7), (ex + 1, -7), (ex + 2, -7)], INK)
        c.dots([(ex - 1, -6), (ex + 2, -6), (ex - 1, -5), (ex + 2, -5)], EYE_WHITE)
        c.dots([(ex, -6), (ex + 1, -6), (ex, -5), (ex + 1, -5)], raw("#3f74b8"))
        c.dots([(ex + 1, -5) if ex < 0 else (ex, -5)], PUPIL)
        c.dots([(ex, -6) if ex < 0 else (ex + 1, -6)], raw("#ffffff"))
        c.dots([(ex - 2, -4) if ex < 0 else (ex + 3, -4)], ("skin", 3))   # smile lines
    c.dots([(0, -3), (0, -2), (1, -1)], ("skin", 2))
    c.dots([(-1, 0), (0, 0), (1, 0)], ("skin", 3))
    c.dots([(-3, 3), (-2, 4), (-1, 4), (0, 4), (1, 4), (2, 4), (3, 3)], raw("#b06058"))
    c.dots([(-5, 2), (5, 2)], ("skin", 3))
    c.dots([(-7, -1), (-6, -1), (6, -1), (7, -1)], raw("#f2a08e"))
    # The magic wand poking up in the corner, its tip twinkling.
    for k in range(10):
        c.dots([(20 + k // 3, 26 - k)], raw("#2a2630"))
    c.dots([(23, 17), (23, 16), (24, 16)], raw("#f4f2ee"))
    c.dots([(24, 13), (24, 14), (23, 14), (25, 14), (24, 15)], raw("#fff2a0"))
    c.outline(width=1)
    c.dots([(21, 11), (27, 12), (20, 15)], raw("#ffffff"))
    return c


# =====================================================================================
# Snowball: a small white kitten with a grey patch on her head, pink ears and odd eyes
# (amber and blue). Her in-game body is pixelled too (see "Snowball's body" below).
# =====================================================================================

SNOWBALL = {
    "fur": ["#ffffff", "#f6f2f4", "#e2dbe4", "#c6bccc", "#a49aae"],
    "patch": ["#a9a3b0", "#8a8492", "#6e6878"],
    "pink": ["#ffc2c4", "#f2a4a0", "#d98482"],
    "stripe": ["#4a4656", "#2a2833", "#1c1a24"],
}
FUR = "fur"


def snowball_portrait():
    c = Canvas(64, 58, SNOWBALL)
    front_shadow = (0.6, 0.8)
    # Body: a round chest sitting up, front legs and paws.
    c.poly([(-9, 8), (9, 8), (14, 14), (17, 22), (18.5, 34), (-18.5, 34), (-17, 22), (-14, 14)], (FUR, 1))
    body = c.region([FUR]) | {(x, y) for x in range(-19, 20) for y in range(29, 34)}
    c.band(body, front_shadow, 3, +1)
    c.band(body, (-0.6, -0.8), 1, -1)
    c.line(-5, 16, -6, 28, (FUR, 3))     # front legs
    c.line(5, 16, 6, 28, (FUR, 3))
    c.dots([(-3, 12), (-2, 13), (2, 13), (3, 12), (-1, 14), (0, 14), (1, 14)], (FUR, 2))   # chest fluff
    # Ears with pink insides.
    for side in (-1, 1):
        c.poly([(side * 4, -12), (side * 15, -24), (side * 15.5, -4)], (FUR, 1))
        c.poly([(side * 7, -11), (side * 13.6, -20), (side * 13.6, -8)], ("pink", 1))
        c.dots([(side * 13, -18), (side * 13, -17)], ("pink", 0))
        c.dots([(side * 12, -10), (side * 11, -10)], ("pink", 2))
    # The head: wide cheeks, a round crown.
    c.ellipse(0, -3, 14.5, 12, (FUR, 1))
    c.ellipse(0, 3, 12, 6.5, (FUR, 1))
    head = {(x, y) for (x, y) in c.region([FUR]) if y < 10}
    c.band(head, front_shadow, 2, +1)
    c.band(head, (-0.6, -0.8), 1, -1)
    # The grey patch on top of her head.
    c.poly([(-6, -15.5), (6, -15.5), (4.6, -10.6), (1, -8.6), (-1, -8.6), (-4.6, -10.6)], ("patch", 1))
    c.dots([(-4, -14), (-3, -14), (-2, -15)], ("patch", 0))
    c.dots([(3, -11), (2, -10), (4, -12)], ("patch", 2))
    # Odd eyes: amber on her right (our left), blue on her left.
    for side, ramp in ((-1, ("#ffd877", "#f2b43a", "#b8801c")), (1, ("#9ed4ff", "#4aa8ff", "#2a6cc0"))):
        ex = side * 6
        c.ellipse(ex, -2, 3.9, 4.1, INK)
        c.ellipse(ex, -2, 3.0, 3.2, raw(ramp[1]))
        c.dots([(ex + dx, y) for dx in (-2, -1, 0, 1) for y in (0,)], raw(ramp[2]))
        c.dots([(ex - 1, -3), (ex - 1, -2), (ex, -3), (ex, -2), (ex - 1, -1), (ex, -1)], PUPIL)
        c.dots([(ex - 2, -4), (ex - 1, -4)], raw("#ffffff"))
        c.dots([(ex + 1, 1)], raw(ramp[0]))
    # Pink nose, a little "w" mouth and whiskers.
    c.dots([(-2, 3), (-1, 3), (0, 3), (1, 3), (-1, 4), (0, 4)], ("pink", 1))
    c.dots([(-1, 3)], ("pink", 0))
    c.dots([(-1, 5), (-2, 6), (-3, 7), (0, 5), (1, 6), (2, 7), (-4, 6), (3, 6)], raw("#7a6a7a"))
    for side in (-1, 1):
        c.line(side * 8, 4, side * 18, 2, raw("#b0aabc"))
        c.line(side * 8, 6, side * 18, 7, raw("#b0aabc"))
    # Pink cheeks.
    c.dots([(-10, 3), (-9, 3), (9, 3), (10, 3)], ("pink", 0))
    c.outline(width=1)
    return c


# -- Snowball's body -------------------------------------------------------------------
# The cat rig in cat_fighter.gd: a flat torso, a head in front, front legs (the "arm" parts), hind legs and a
# two-part tail. Each part is a fill-only sprite (no outline) plus an "_ink" sprite: the same silhouette grown
# by the outline width, all in ink. The game draws every ink under all the fur, so the body, legs and tail read
# as one furry shape with one outline, instead of outlined sticks (like the code-drawn cat did).
# Sizes follow CatFighter._silhouette() (game units x DENSITY). The snow tiger (her ultimate) has its own parts
# below, in its own folder.

AMBER = ("#ffe08a", "#f2b43a", "#b8801c")
BLUE = ("#a8dcff", "#4aa8ff", "#2a6cc0")
ICE = ("#e0f6ff", "#8fd8ff", "#4a9ccc")
CAT_INK = raw("#18141c")
CAT_LINE = raw("#7a6a7a")
WHISKER = raw("#c2bccc")
FANG = raw("#ffffff")
CAT_MOUTH = raw("#5a1e24")
CAT_TONGUE = raw("#ff7a8a")


def seg(c, a, b, r, v, **kw):
    """A capsule from a to b with radius r (a pixel is filled when its centre is inside)."""
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    ll = dx * dx + dy * dy or 1.0
    for x, y in c.coords():
        px, py = x + 0.5, y + 0.5
        t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / ll))
        qx, qy = ax + dx * t - px, ay + dy * t - py
        if qx * qx + qy * qy <= r * r:
            c.set(x, y, v, **kw)


def thick_line(c, pts, w, v, **kw):
    for i in range(len(pts) - 1):
        seg(c, pts[i], pts[i + 1], w / 2.0, v, **kw)


def ink_of(c, width=2):
    """The ink layer for a fill-only sprite: its silhouette grown by `width` texels, all in ink."""
    k = c.copy()
    k.outline(width)
    for x, y in k.coords():
        if k.get(x, y) is not None:
            k.set(x, y, ("raw", OUTLINE))
    return k


def fur_shade(c, light=1, shadow=3, deep=1):
    region = c.region([FUR])
    c.band(region, SHADOW_DIR, shadow, +1)
    if deep:
        c.band(region, SHADOW_DIR, deep, +1)
    if light:
        c.band(region, (-SHADOW_DIR[0], -SHADOW_DIR[1]), light, -1)
    return region


def tufts(c, pts, level=2):
    """Little fur strokes: short diagonal pairs of darker pixels."""
    for x, y in pts:
        c.dots([(x, y), (x + 1, y + 1)], (FUR, level), only=[FUR])


def cat_torso():
    c = Canvas(56, 36, SNOWBALL)
    # A flat capsule, a bit fuller at the chest (front, +x) and a round rump at the back.
    seg(c, (-10, 0.5), (10, 0.5), 10, (FUR, 1))
    c.ellipse(11, 1, 11, 10.6, (FUR, 1))
    c.ellipse(-11, 0.5, 10.4, 10.4, (FUR, 1))
    fur_shade(c, shadow=4, deep=2)
    region = c.region([FUR])
    c.band(region, (0, 1), 3, +1)                  # the belly in shadow
    c.band(region, (0, -1), 2, -1)                 # light along the back
    # Chest fluff at the front, a soft fold where the shoulder meets the chest, tufts along the flank.
    c.dots([(18, 3), (19, 4), (17, 5), (18, 6), (16, 7), (17, 8)], (FUR, 2), only=[FUR])
    c.dots([(19, 5), (18, 7)], (FUR, 0), only=[FUR])
    tufts(c, [(-14, 4), (-6, 6), (2, 5), (9, 6)])
    c.dots([(-4, -7), (-3, -7), (4, -8), (5, -8)], (FUR, 0), only=[FUR])
    return c


def cat_head_base(flat):
    c = Canvas(52, 44, SNOWBALL)
    # The far ear, behind and in shadow.
    far = [(-8, -5), (-14, -12), (-2, -9)] if flat else [(-8, -5), (-6, -17), (0, -9)]
    c.poly(far, (FUR, 3))
    c.poly([far[0], (far[1][0] * 0.8 + far[0][0] * 0.2, far[1][1] * 0.8 + far[0][1] * 0.2), far[2]], ("pink", 2))
    c.poly([(far[0][0] + 1.5, far[0][1] - 0.5), (far[1][0] * 0.7 + far[2][0] * 0.3, far[1][1] * 0.7 + far[2][1] * 0.3),
            (far[2][0] - 1, far[2][1])], (FUR, 3))
    # Head and muzzle as one shape, with fluffy cheeks at the back.
    c.ellipse(0, 0, 10.6, 10.2, (FUR, 1))
    c.ellipse(8.0, 3.4, 5.0, 4.4, (FUR, 1))
    c.poly([(-9, -1), (-13.5, 2), (-11, 3), (-14, 5.5), (-10.5, 6.5), (-12, 8.5), (-6, 8)], (FUR, 1))
    head = {(x, y) for (x, y) in c.coords() if c.get(x, y) == (FUR, 1)}
    c.band(head, SHADOW_DIR, 4, +1)
    c.band(head, SHADOW_DIR, 1, +1)
    c.band(head, (0.55, -0.85), 2, -1)
    c.dots([(-2, -8), (-1, -8), (0, -8), (-3, -7)], (FUR, 0))
    c.dots([(3, 6), (4, 7), (5, 7)], (FUR, 3), only=[FUR])          # under the chin
    c.dots([(-11, 4), (-12, 6), (-10, 7)], (FUR, 3), only=[FUR])     # cheek fluff strands
    # The grey patch on top of her head.
    c.poly([(-4.5, -9.2), (0, -10.8), (4.6, -9.8), (5.8, -8), (2, -5.4), (-3.4, -6.2)], ("patch", 1), only=[FUR])
    c.dots([(-3, -9), (-2, -10), (-1, -10)], ("patch", 0))
    c.dots([(3, -7), (2, -6), (4, -8)], ("patch", 2))
    # The near ear, with its pink inside.
    near = [(-2, -8.6), (-11, -15), (5, -9.6)] if flat else [(-0.5, -8.8), (3.4, -19.5), (10.4, -5.6)]
    c.poly(near, (FUR, 1))
    m = ((near[0][0] + near[2][0]) / 2, (near[0][1] + near[2][1]) / 2)
    inner = [(near[0][0] * 0.72 + near[2][0] * 0.28, near[0][1] * 0.72 + near[2][1] * 0.28 - 0.4),
             (near[1][0] * 0.78 + m[0] * 0.22, near[1][1] * 0.78 + m[1] * 0.22),
             (near[2][0] * 0.72 + near[0][0] * 0.28, near[2][1] * 0.72 + near[0][1] * 0.28 - 0.4)]
    c.poly(inner, ("pink", 1))
    c.shade(["pink"], shadow=1, light=0)
    ear = {(x, y) for (x, y) in c.coords() if _inside(near, x + 0.5, y + 0.5)}
    c.band({p for p in ear if c.get(*p) and c.get(*p)[0] == FUR}, (-0.4, 0.9), 1, +1)
    # Nose and blush.
    c.dots([(12, 0), (13, 0), (12, 1)], ("pink", 1))
    c.dots([(13, 1)], ("pink", 2))
    c.dots([(12, -1)], ("pink", 0))
    c.dots([(7, 3), (8, 3)], ("pink", 0), only=[FUR])
    return c


def cat_eye(c, iris, look="open"):
    hi, mid, lo = (raw(h) for h in iris)
    if look == "open":
        c.ellipse(5.5, -1.5, 3.4, 3.9, CAT_INK)
        c.ellipse(5.5, -1.5, 2.5, 3.0, mid)
        c.dots([(4, -4), (5, -4), (6, -4)], lo)                      # the lid's shadow on the iris
        c.dots([(4, 0), (5, 1), (6, 1), (7, 0)], hi)                 # light in the lower iris
        c.dots([(6, -3), (6, -2), (6, -1), (5, -2), (5, -1)], PUPIL)
        c.dots([(4, -3), (5, -3)], raw("#ffffff"))                     # the shine
    elif look == "big":     # launched: huge black pupils, pure panic
        c.ellipse(5.5, -2.5, 3.8, 4.2, CAT_INK)
        c.ellipse(5.5, -2.5, 2.9, 3.3, mid)
        c.ellipse(5.8, -2.4, 2.1, 2.5, PUPIL)
        c.dots([(4, -5), (4, -4), (3, -4)], raw("#ffffff"))
        c.dots([(5, 0), (6, 0)], hi)
    elif look == "saucer":  # sting from behind: wide white eye, tiny pupil
        c.ellipse(5.5, -2.5, 3.8, 4.2, CAT_INK)
        c.ellipse(5.5, -2.5, 2.9, 3.3, raw("#ffffff"))
        c.dots([(6, -3), (6, -2)], PUPIL)
    elif look == "narrow":  # angry / shouting: half closed under a scowl
        c.rect(3, -2, 9, 1, CAT_INK)
        c.rect(4, -1, 8, 1, mid)
        c.dots([(6, -1), (6, 0)], PUPIL)
        c.dots([(4, 0), (5, 0)], hi)
        c.line(2, -5, 9, -2, CAT_INK)
        c.line(2, -4, 8, -2, CAT_INK)
    elif look == "blink":
        c.dots([(3, -1), (4, 0), (5, 0), (6, 0), (7, 0), (8, -1)], CAT_INK)
    elif look == "squeeze":  # >_<
        c.dots([(3, -5), (4, -4), (5, -3), (6, -2), (5, -1), (4, 0), (3, 1)], CAT_INK)
        c.dots([(4, -5), (5, -4), (6, -3), (7, -2), (6, -1), (5, 0), (4, 1)], CAT_INK)
    elif look == "x":
        c.line(3, -5, 8, 0, CAT_INK)
        c.line(3, 0, 8, -5, CAT_INK)
    elif look == "spiral":
        c.dots([(4, -5), (5, -5), (6, -5), (7, -4), (8, -3), (8, -2), (7, -1), (6, 0), (5, 0), (4, -1), (3, -2),
                (3, -3), (5, -3), (6, -3), (6, -2)], CAT_INK)


def cat_mouth(c, look):
    if look == "w":         # the little "w" under the nose
        c.dots([(12, 2), (12, 3)], CAT_LINE)
        c.dots([(9, 4), (10, 5), (11, 4), (12, 4), (13, 5), (14, 4)], CAT_LINE)
    elif look == "hiss":    # wide open, fangs out
        c.poly([(7.5, 4), (14.6, 3.2), (13.2, 9.6), (8.6, 9.0)], CAT_MOUTH)
        c.dots([(12, 2)], CAT_LINE)
        c.dots([(11, 4), (12, 4), (11, 5)], FANG)
        c.dots([(9, 8), (9, 7)], FANG)
        c.dots([(10, 8), (11, 8), (11, 7)], CAT_TONGUE)
    elif look == "tongue":  # KO / dizzy: slack, tongue out
        c.dots([(12, 2), (12, 3)], CAT_LINE)
        c.dots([(10, 5), (11, 4), (12, 4), (13, 5)], CAT_LINE)
        c.dots([(12, 5), (11, 6), (12, 6), (12, 7)], CAT_TONGUE)
        c.dots([(13, 6)], raw("#d85060"))
    elif look == "teeth":   # gritted
        c.rect(9, 4, 14, 6, FANG)
        c.dots([(9, 5), (10, 5), (11, 5), (12, 5), (13, 5)], raw("#b0a8b4"))
        c.dots([(8, 4), (8, 5), (9, 3), (10, 3), (11, 3), (12, 3), (13, 3), (14, 4), (14, 5),
                (9, 6), (10, 6), (11, 6), (12, 6), (13, 6)], CAT_LINE)


CAT_FACES = {
    "normal": ("open", "w", False), "blink": ("blink", "w", False), "shout": ("narrow", "hiss", False),
    "hurt": ("squeeze", "hiss", True), "ko": ("x", "tongue", True), "sting_back": ("saucer", "hiss", True),
    "sting_front": ("squeeze", "teeth", True), "wince": ("squeeze", "teeth", True),
    "launch": ("big", "hiss", True), "dizzy": ("spiral", "tongue", True), "angry": ("narrow", "hiss", True),
}


def cat_faces(iris):
    bases = {flat: cat_head_base(flat) for flat in (False, True)}
    faces = {}
    for name, (eye, mouth, flat) in CAT_FACES.items():
        f = bases[flat].copy()
        cat_eye(f, iris, eye)
        cat_mouth(f, mouth)
        f.outline()
        # Whiskers go over the outline: thin and pale, sticking out past the muzzle.
        for a, b in (((13, 3), (22, 1)), ((13, 5), (21, 7))):
            f.line(*a, *b, WHISKER)
        faces[name] = f
    return faces


def cat_leg():
    """Front upper leg: a slim capsule, a highlight down the front."""
    c = Canvas(16, 32, SNOWBALL)
    seg(c, (0, -7), (0, 7), 4.2, (FUR, 1))
    fur_shade(c, shadow=2, deep=0)
    c.dots([(1, y) for y in range(-5, 4)], (FUR, 0), only=[FUR])
    return c


def cat_thigh():
    """Hind upper leg: the round haunch at the top, narrowing to the hock."""
    c = Canvas(20, 34, SNOWBALL)
    c.ellipse(0, -4, 6.4, 8.4, (FUR, 1))
    seg(c, (0, -4), (0.5, 9.5), 4.0, (FUR, 1))
    fur_shade(c, shadow=3, deep=1)
    c.dots([(-4, 1), (-3, 3), (-2, 4), (-1, 5)], (FUR, 3), only=[FUR])   # the curve of the haunch
    c.dots([(2, -8), (3, -7), (2, -6)], (FUR, 0), only=[FUR])
    return c


def cat_paw(length, claws=False):
    """Lower leg and paw: a slim shin ending in a round paw pointing forward, toes and a pink toe bean."""
    half = round(length + 2.4)
    c = Canvas(24, 2 * half + 12, SNOWBALL)
    foot = half - 3
    seg(c, (0, -half), (0, foot), 3.8, (FUR, 1))
    c.ellipse(1.8, foot + 0.5, 5.2, 3.4, (FUR, 1))
    fur_shade(c, shadow=2, deep=0)
    c.dots([(1, y) for y in range(-half + 2, foot - 3)], (FUR, 0), only=[FUR])
    for x in (2, 5):                                                     # toes
        c.dots([(x, foot - 1), (x, foot), (x, foot + 1)], (FUR, 3), only=[FUR])
    c.dots([(-3, foot + 3), (-2, foot + 3), (-1, foot + 3)], ("pink", 1))   # a toe bean peeking out
    if claws:
        for dy in (-2, 0, 2):
            y = foot + dy
            c.dots([(7, y), (8, y), (9, y + 1)], FANG)
            c.dots([(7, y - 1), (8, y - 1), (9, y), (10, y + 1), (10, y + 2), (9, y + 2), (8, y + 1)], CAT_INK,
                   only=None)
            c.dots([(7, y), (8, y), (9, y + 1)], FANG)
    return c


def cat_tail(tip):
    """A tail segment, base at -y and tip at +y. The tip segment tapers to a round end."""
    c = Canvas(16, 32, SNOWBALL)
    if tip:
        seg(c, (0, -7.8), (0, 4), 3.6, (FUR, 1))
        c.ellipse(0, 6, 3.0, 3.6, (FUR, 1))
    else:
        seg(c, (0, -7.8), (0, 7.8), 3.8, (FUR, 1))
    fur_shade(c, shadow=2, deep=0)
    c.dots([(0, y) for y in range(-9, 8, 3)], (FUR, 0), only=[FUR])
    return c


def cat_parts():
    parts = {}
    eyes = [("", AMBER), ("_blue", BLUE)]
    for suffix, iris in eyes:
        for name, canvas in cat_faces(iris).items():
            parts["head_" + name + suffix] = canvas
    body = {"torso": cat_torso(), "upper_arm": cat_leg(), "lower_arm": cat_paw(7.0),
            "lower_arm_claws": cat_paw(7.0, claws=True), "upper_leg": cat_thigh(),
            "lower_leg": cat_paw(7.5), "tail": cat_tail(False), "tail_tip": cat_tail(True)}
    for name, canvas in body.items():
        parts[name] = canvas
        parts[name + "_ink"] = ink_of(canvas)
    return parts


# -- The snow tiger (Snowball's ultimate) ---------------------------------------------------
# Her big cousin: the same rig as the cat, but a predator. Icy blue-white fur, bold forked navy stripes, a broad
# head with a heavy brow and a spiky frost ruff, glowing ice eyes with slit pupils, fangs, a frosty rim light
# along the back and ice-blue claws.

TIGER = {
    "fur": ["#ffffff", "#eef4fb", "#d3e0ee", "#adbfd6", "#8597b4"],
    "stripe": ["#3c4766", "#232a40", "#141826"],
    "pink": ["#d9e6f5", "#a9bcd6", "#7d90b0"],     # inside the ears, toe beans
    "ice": ["#f0fdff", "#9fe8ff", "#45b6ee"],
}
T_NOSE = raw("#2a3046")
T_NOSE_HI = raw("#5c6a8c")
T_GLOW = raw("#e8fbff")
T_CLAW = ("ice", 1)
DARK = ("stripe", 1)
DEEP = ("stripe", 2)


def frost_rim(c, region=None):
    """An icy rim light along the top edge of the fur."""
    region = region or c.region([FUR])
    for x, y in region:
        if (x, y - 1) not in region and c.get(x, y)[0] == FUR:
            c.set(x, y, ("ice", 0))


def wedge(c, base, tip, w, v=DARK, **kw):
    """A stripe tapering from width `w` at `base` to a point at `tip`."""
    (bx, by), (tx, ty) = base, tip
    dx, dy = tx - bx, ty - by
    n = math.hypot(dx, dy) or 1.0
    px, py = -dy / n * w / 2, dx / n * w / 2
    c.poly([(bx + px, by + py), (tx, ty), (bx - px, by - py)], v, **kw)


def tiger_torso():
    c = Canvas(60, 44, TIGER)
    # Broad shoulders with a hump at the front, a lean waist, a strong rump; shaggy frost fur under the belly.
    seg(c, (-10, 0.5), (10, 0.5), 10, (FUR, 1))
    c.ellipse(11, 0.5, 12, 11, (FUR, 1))
    c.ellipse(8, -4.5, 9, 7.5, (FUR, 1))
    c.ellipse(-11, 0.5, 10.6, 10.6, (FUR, 1))
    c.poly([(-15, 8), (-12, 13), (-9, 9.5), (-5, 13.5), (-2, 10), (2, 14), (5, 10.5), (9, 14.5), (12, 10.5),
            (16, 13), (18, 8), (0, 9)], (FUR, 1))
    region = fur_shade(c, shadow=4, deep=2)
    c.band(region, (0, 1), 3, +1)
    c.band(region, (0, -1), 2, -1)
    # A white belly and chest ruff, catching the light.
    for x, y in region:
        if y >= 7 and c.get(x, y)[1] > 1:
            c.set(x, y, (FUR, 2))
    c.dots([(20, 4), (21, 5), (19, 6), (20, 7), (18, 8), (19, 9)], (FUR, 3), only=[FUR])
    tufts(c, [(-14, 5), (-7, 7), (1, 6), (8, 7)], level=3)
    # Bold stripes from the spine, most of them forking into two prongs on the flank.
    for x, length, fork in ((-19, 11, False), (-12.5, 17, True), (-5, 15, False), (2, 18, True),
                            (9.5, 14, True), (16, 9, False)):
        top = -13
        wedge(c, (x, top), (x + 3.5, top + length), 5.6, only=[FUR])
        if fork:
            wedge(c, (x + 2.0, top + length * 0.4), (x - 2.6, top + length * 0.8), 3.4, only=[FUR])
    # The spine is darker where the stripes meet.
    for x, y in region:
        if (x, y - 2) not in region and c.get(x, y)[0] == "stripe":
            c.set(x, y, DEEP)
    frost_rim(c, region)
    return c


def tiger_head_base(flat):
    c = Canvas(56, 48, TIGER)
    # The far ear: short, rounded, dark-backed.
    far = [(-7, -6), (-14, -12.5), (-3, -10)] if flat else [(-7, -6), (-5.5, -15.5), (0, -9)]
    c.poly(far, (FUR, 3))
    thick_line(c, [far[0], far[1], far[2]], 2.0, DARK)
    # Head, a broad muzzle, a square jaw and a heavy brow, as one shape.
    c.ellipse(0, 0, 11.0, 10.4, (FUR, 1))
    c.ellipse(8.6, 3.6, 5.8, 4.8, (FUR, 1))
    c.ellipse(5.0, -4.6, 7.0, 5.0, (FUR, 1))
    c.poly([(1, 5), (12.5, 5), (11.5, 9.6), (3.5, 10.4)], (FUR, 1))
    # A big spiky frost ruff sweeping back from the cheeks.
    c.poly([(-6, -5), (-13.5, -2.5), (-11.5, 0), (-16.5, 3.5), (-12.5, 5), (-15.5, 9.5), (-9.5, 9),
            (-8, 12.5), (-3.5, 9.8), (1, 8)], (FUR, 1))
    head = {(x, y) for (x, y) in c.coords() if c.get(x, y) == (FUR, 1)}
    c.band(head, SHADOW_DIR, 4, +1)
    c.band(head, SHADOW_DIR, 1, +1)
    c.band(head, (0.55, -0.85), 2, -1)
    # A white muzzle and chin.
    c.ellipse(9.2, 4.6, 4.4, 3.6, (FUR, 0), only=[FUR])
    c.ellipse(7.0, 8.4, 4.0, 2.0, (FUR, 1), only=[FUR])
    # Ruff fur strands.
    for a, b in (((-14, 4), (-10, 5)), ((-13, 9), (-9, 8.5))):
        c.line(*a, *b, (FUR, 3), only=[FUR])
    # Stripes: tapering bars on the forehead, a dark streak back from the eye, wedges across cheek and ruff.
    for x, top, bottom in ((-6.5, -10, -4.5), (-2.8, -11, -5.5), (1.0, -10.5, -6.5)):
        wedge(c, (x, top), (x + 0.6, bottom), 3.0, only=[FUR])
    wedge(c, (4.5, -9.4), (6.6, -7.4), 2.0, only=[FUR])
    wedge(c, (-6, 0), (4, -1.2), 2.6, only=[FUR])                 # the eye streak
    wedge(c, (-13, 2.4), (-2, 3.4), 3.6, only=[FUR])
    wedge(c, (-14, 7.0), (-4, 6.6), 3.2, only=[FUR])
    wedge(c, (-8, 11.0), (-3, 9.4), 2.0, only=[FUR])
    wedge(c, (-3, 9.2), (3, 7.2), 1.8, only=[FUR])                 # under the jaw
    # A glowing frost mark between the brows.
    c.dots([(3, -8), (2, -7), (3, -7), (4, -7), (3, -6)], ("ice", 1))
    c.dots([(3, -7)], ("ice", 0))
    # Whisker spots on the muzzle.
    c.dots([(9, 3), (11, 3), (10, 5), (12, 5)], ("fur", 3), only=[FUR])
    # The near ear: rounded, dark rim, pale inside with white tufts.
    near = [(-3, -8.6), (-11.5, -14), (3, -10)] if flat else [(-1.5, -8.8), (1.8, -18), (8.2, -7.2)]
    tip = near[1]
    c.poly(near, (FUR, 1))
    thick_line(c, [near[0], tip], 2.4, DARK)                        # the dark back of the ear
    thick_line(c, [tip, (tip[0] * 0.7 + near[2][0] * 0.3, tip[1] * 0.7 + near[2][1] * 0.3)], 2.0, DARK)
    m = ((near[0][0] + near[2][0]) / 2, (near[0][1] + near[2][1]) / 2)
    inner = [(near[0][0] * 0.7 + near[2][0] * 0.3, near[0][1] * 0.7 + near[2][1] * 0.3 - 0.4),
             (tip[0] * 0.72 + m[0] * 0.28, tip[1] * 0.72 + m[1] * 0.28),
             (near[2][0] * 0.7 + near[0][0] * 0.3, near[2][1] * 0.7 + near[0][1] * 0.3 - 0.4)]
    c.poly(inner, ("pink", 1))
    c.shade(["pink"], shadow=1, light=0)
    c.line(round(m[0]), round(m[1]) - 1, round(inner[1][0]), round(inner[1][1]) + 1, (FUR, 0))
    # A broad dark nose.
    c.poly([(11.5, -1.2), (15.2, -1.2), (14.6, 1.4), (13, 2.2)], T_NOSE)
    c.dots([(12, -1), (13, -1)], T_NOSE_HI)
    frost_rim(c)
    return c


def tiger_eye(c, look):
    hi, mid, lo = raw(ICE[0]), raw(ICE[1]), raw(ICE[2])
    if look == "open":      # a hard, glowing stare under a heavy brow
        c.poly([(2.4, -3.8), (9.0, -2.4), (8.4, 0.8), (3.4, 0.6)], CAT_INK)
        c.poly([(3.4, -2.8), (8.0, -1.8), (7.6, 0.0), (4.0, -0.2)], mid)
        c.dots([(4, -2), (5, -2)], lo)
        c.dots([(4, -1), (7, -1)], hi)
        c.dots([(6, -2), (6, -1)], PUPIL)                              # a slit pupil
        c.dots([(3, -2)], T_GLOW)
        c.line(1, -5, 9, -3, CAT_INK)                                  # the brow
        c.dots([(10, -2)], T_GLOW)                                     # a glint off the corner
    elif look == "narrow":  # shouting: a slit of light
        c.rect(3, -2, 9, 1, CAT_INK)
        c.rect(4, -1, 8, 0, mid)
        c.dots([(4, -1)], T_GLOW)
        c.dots([(6, -1)], PUPIL)
        c.line(1, -5, 9, -2, CAT_INK)
        c.line(1, -4, 8, -2, CAT_INK)
    else:
        cat_eye(c, ICE, look)


def tiger_mouth(c, look):
    if look == "w":         # a hard line, one fang hanging over the lip
        c.dots([(13, 2), (13, 3)], CAT_LINE)
        c.dots([(8, 5), (9, 5), (10, 6), (11, 6), (12, 5), (13, 4), (14, 4)], CAT_LINE)
        c.dots([(11, 7), (11, 8)], FANG)
        c.dots([(12, 7), (12, 8), (11, 9), (10, 8), (10, 7)], CAT_INK)
    elif look == "hiss":    # a roar: wide open, long upper fangs
        c.poly([(6.5, 4), (15.4, 3.0), (14.0, 11.2), (8.0, 10.4)], CAT_MOUTH)
        c.dots([(13, 2)], CAT_LINE)
        c.dots([(12, 4), (13, 4), (12, 5), (13, 5), (12, 6), (12, 7)], FANG)
        c.dots([(8, 4), (8, 5), (8, 6)], FANG)
        c.dots([(9, 9), (9, 10), (13, 9), (13, 10)], FANG)
        c.dots([(10, 10), (11, 10), (11, 9)], CAT_TONGUE)
    else:
        cat_mouth(c, look)


def tiger_faces():
    bases = {flat: tiger_head_base(flat) for flat in (False, True)}
    faces = {}
    for name, (eye, mouth, flat) in CAT_FACES.items():
        f = bases[flat].copy()
        tiger_eye(f, eye)
        tiger_mouth(f, mouth)
        f.outline()
        for a, b in (((14, 3), (24, 0)), ((14, 5), (24, 6)), ((13, 6), (22, 9))):
            f.line(*a, *b, WHISKER)
        faces[name] = f
    return faces


def tiger_leg():
    """Front upper leg: thick and muscled, chevron stripes."""
    c = Canvas(18, 32, TIGER)
    seg(c, (0, -7), (0, 7), 4.8, (FUR, 1))
    c.ellipse(0.4, -4, 5.4, 5.0, (FUR, 1))
    fur_shade(c, shadow=2, deep=1)
    c.dots([(2, y) for y in range(-6, 4)], (FUR, 0), only=[FUR])
    for y in (-5, 0.5, 6):
        wedge(c, (-6, y - 1), (3, y + 1.2), 3.8, only=[FUR])
    return c


def tiger_thigh():
    """Hind upper leg: a big haunch."""
    c = Canvas(22, 36, TIGER)
    c.ellipse(0, -4, 7.2, 9.0, (FUR, 1))
    seg(c, (0, -4), (0.5, 9.5), 4.4, (FUR, 1))
    fur_shade(c, shadow=3, deep=1)
    c.dots([(-5, 1), (-4, 3), (-3, 4), (-2, 5)], (FUR, 3), only=[FUR])
    for y, w in ((-8, 4.0), (-2.5, 4.4), (3, 3.8), (8, 3.0)):
        wedge(c, (-8, y - 1.2), (3.5, y + 1.4), w, only=[FUR])
    frost_rim(c)
    return c


def tiger_paw(length, claws=False):
    """Lower leg and a big paw with dark toe beans; ice-blue claws when they are out."""
    half = round(length + 2.4)
    c = Canvas(28, 2 * half + 14, TIGER)
    foot = half - 3
    seg(c, (0, -half), (0, foot), 4.2, (FUR, 1))
    c.ellipse(2.2, foot + 0.6, 6.2, 4.0, (FUR, 1))
    fur_shade(c, shadow=2, deep=0)
    c.dots([(1, y) for y in range(-half + 2, foot - 3)], (FUR, 0), only=[FUR])
    for x in (2, 5):
        c.dots([(x, foot - 1), (x, foot), (x, foot + 1)], (FUR, 3), only=[FUR])
    c.dots([(-3, foot + 4), (-2, foot + 4), (-1, foot + 4), (0, foot + 4)], ("pink", 2))
    for y in (-half + 3, -half + 8):
        wedge(c, (-5, y - 1), (3, y + 0.8), 3.4, only=[FUR])
    if claws:
        for dy in (-2, 0, 2):
            y = foot + dy
            c.dots([(8, y - 1), (9, y - 1), (10, y), (11, y + 1), (12, y + 2), (11, y + 2), (10, y + 1), (9, y + 1),
                    (8, y + 1)], CAT_INK)
            c.dots([(8, y), (9, y), (10, y + 1)], T_CLAW)
            c.dots([(11, y + 2)], T_GLOW)
    return c


def tiger_tail(tip):
    """A thick ringed tail; the tip segment ends in a dark tuft."""
    c = Canvas(18, 34, TIGER)
    if tip:
        seg(c, (0, -7.8), (0, 4), 4.0, (FUR, 1))
        c.ellipse(0, 6.4, 3.6, 4.2, (FUR, 1))
    else:
        seg(c, (0, -7.8), (0, 7.8), 4.2, (FUR, 1))
    fur_shade(c, shadow=2, deep=0)
    c.dots([(1, y) for y in range(-9, 8, 3)], (FUR, 0), only=[FUR])
    for y in ((-7, -1, 5) if not tip else (-7, -1)):
        c.poly([(-5, y - 2), (5, y), (5, y + 2.6), (-5, y + 0.6)], DARK, only=[FUR])
    if tip:
        c.rect(-5, 4, 6, 12, DARK, only=[FUR])
        c.dots([(1, 5), (1, 7), (0, 9)], ("stripe", 0), only=["stripe"])
    return c


def tiger_parts():
    parts = {"head_" + name: canvas for name, canvas in tiger_faces().items()}
    body = {"torso": tiger_torso(), "upper_arm": tiger_leg(), "lower_arm": tiger_paw(7.0),
            "lower_arm_claws": tiger_paw(7.0, claws=True), "upper_leg": tiger_thigh(),
            "lower_leg": tiger_paw(7.5), "tail": tiger_tail(False), "tail_tip": tiger_tail(True)}
    for name, canvas in body.items():
        parts[name] = canvas
        parts[name + "_ink"] = ink_of(canvas)
    return parts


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


def kai():
    parts = {"head_" + k: v for k, v in kai_faces().items()}
    parts.update({"torso": kai_torso(), "upper_arm": kai_upper_arm(), "lower_arm": sleeve_forearm(KAI, FLEECE),
                  "upper_leg": kai_thigh(), "lower_leg": kai_shin(), "portrait": kai_portrait()})
    return parts


def philas():
    parts = {"head_" + k: v for k, v in philas_faces().items()}
    parts.update({"torso": philas_torso(), "upper_arm": philas_upper_arm(),
                  "lower_arm": sleeve_forearm(PHILAS, BEIGE), "upper_leg": philas_thigh(),
                  "lower_leg": philas_shin(), "portrait": philas_portrait()})
    return parts


def snowball():
    parts = cat_parts()
    parts["portrait"] = snowball_portrait()
    return parts


def snowball_tiger():
    return tiger_parts()


def grandma():
    return {"portrait": grandma_portrait()}


def jan():
    return {"portrait": jan_portrait()}


def ivar():
    return {"portrait": ivar_portrait()}


def janna():
    return {"portrait": janna_portrait()}


def johan():
    return {"portrait": johan_portrait()}


FIGHTERS = {"chris": chris, "kai": kai, "philas": philas, "snowball": snowball, "snowball_tiger": snowball_tiger,
           "grandma": grandma, "jan": jan, "ivar": ivar, "janna": janna, "johan": johan}

if __name__ == "__main__":
    for fid in sys.argv[1:] or FIGHTERS:
        build(fid, FIGHTERS[fid]())
