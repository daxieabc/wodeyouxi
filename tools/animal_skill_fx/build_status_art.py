from __future__ import annotations

import hashlib
import json
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MANIFEST = ROOT / "assets/effects/animal_combat/manifest.json"
STAGED = HERE / "staged"
TAU = 2 * math.pi

PALETTES = {
    "reed": ("#425445", "#70875d", "#aeb67c", "#e0d8a2"),
    "leaf": ("#48583a", "#779557", "#a8b870", "#dcdaa2"),
    "moss": ("#4c594c", "#70866b", "#a2b399", "#d4d7b0"),
    "loam": ("#694f49", "#a37760", "#cb9c73", "#e6c49e"),
    "sand": ("#785c49", "#a88b64", "#d5b87d", "#f0d9a3"),
    "wood": ("#504840", "#88684d", "#bc9568", "#dec49a"),
    "ice": ("#465f69", "#6f9ba4", "#a9cbd0", "#e1e3cf"),
    "tide": ("#47636b", "#639398", "#8fbdba", "#e2dfc2"),
    "cream": ("#796653", "#a98b70", "#d7c3a3", "#f0e2bf"),
    "coral": ("#734f54", "#a46d75", "#ce9593", "#efd0a6"),
    "rust": ("#70484a", "#aa6355", "#d18a69", "#e9be90"),
    "iris": ("#594b66", "#897a9b", "#b8a6c3", "#e3d3c7"),
    "slate": ("#515364", "#777d93", "#abb2bf", "#dfdaca"),
    "honey": ("#795747", "#af8050", "#d8af68", "#efd69a"),
}

STATUS_PIGMENTS = {
    "haste_sign": "honey", "guard_sign": "moss", "command_sign": "rust",
    "hunt_mark": "rust", "fang_mark": "sand", "petal_mark": "coral",
    "growth_sign": "leaf", "armor_break_sign": "rust", "magic_break_sign": "iris",
    "slow_sign": "ice", "wither_feather_sign": "iris", "silence_sign": "slate",
    "charge_sign": "honey", "feather_blessing": "cream", "armor_sign": "wood",
    "resist_sign": "ice", "anchor_sign": "slate", "grass_blessing": "reed",
    "disarm_sign": "rust", "milk_mark": "cream", "grapple_mark": "loam",
    "leaf_assist": "leaf", "cleanse_sign": "tide", "tide_mark": "tide",
    "weakness_sign": "iris", "taunt_sign": "coral", "coin_sign": "honey",
}

SHIELD_PIGMENTS = {
    "bamboo_shield": "reed", "earth_shield": "loam", "ice_shield": "ice",
    "wood_shield": "wood", "leaf_shield": "leaf", "guard_arc": "tide",
    "sand_guard": "sand", "wool_guard": "cream", "shell_guard": "moss",
    "embrace_arc": "coral",
}


class Pigment:
    def __init__(self, size: tuple[int, int], palette: str):
        self.image = Image.new("RGBA", size)
        self.canvas = ImageDraw.Draw(self.image)
        self.colors = PALETTES[palette]

    def polygon(self, points, tint=1, outline=0):
        edge = self.colors[outline] if outline is not None else None
        self.canvas.polygon(points, fill=self.colors[tint], outline=edge)

    def line(self, points, tint=2, width=1):
        self.canvas.line(points, fill=self.colors[tint], width=width)

    def box(self, bounds, tint=2):
        self.canvas.rectangle(bounds, fill=self.colors[tint])

    def oval(self, bounds, tint=1, outline=0):
        edge = self.colors[outline] if outline is not None else None
        self.canvas.ellipse(bounds, fill=self.colors[tint], outline=edge)

    def fleck(self, x, y, tint=2, width=2, height=1):
        self.box((x, y, x + width - 1, y + height - 1), tint)

    def tooth(self, x, y, direction=1):
        self.polygon([(x, y), (x + direction * 7, y + 1), (x + direction * 5, y + 8),
                      (x + direction * 2, y + 12), (x, y + 9)], 2)
        self.line([(x + direction, y + 2), (x + direction * 3, y + 3),
                   (x + direction * 2, y + 8)], 3)

    def petal(self, tip, base, width, tint=1):
        tx, ty = tip
        bx, by = base
        length = max(1.0, math.hypot(tx - bx, ty - by))
        px, py = (by - ty) / length * width, (tx - bx) / length * width
        mid_x, mid_y = (tx + bx) * 0.5, (ty + by) * 0.5
        points = [(tx, ty), (mid_x + px, mid_y + py),
                  (bx + px * 0.3, by + py * 0.3), (bx, by),
                  (bx - px * 0.3, by - py * 0.3), (mid_x - px, mid_y - py)]
        self.polygon([tuple(map(round, point)) for point in points], tint)
        self.line([(bx, by), (round(tx * 0.8 + bx * 0.2), round(ty * 0.8 + by * 0.2))], min(3, tint + 1))

    def dry_brush(self, seed: str, count: int):
        rng = random.Random(seed)
        pixels = self.image.load()
        inside = [
            (x, y) for y in range(1, self.image.height - 1) for x in range(1, self.image.width - 1)
            if pixels[x, y][3] and all(pixels[x + dx, y + dy][3] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        ]
        if not inside:
            return
        for _ in range(count):
            x, y = rng.choice(inside)
            level = 2 if rng.random() < 0.7 else 0
            pixels[x, y] = self._color(level)

    def _color(self, tone):
        value = self.colors[tone].lstrip("#")
        return tuple(int(value[index:index + 2], 16) for index in (0, 2, 4)) + (255,)


def status_icon(art: Pigment, key: str, frame: int):
    p, ln, box, oval, petal = art.polygon, art.line, art.box, art.oval, art.petal
    if key == "haste_sign":
        for x, y in ((4, 21), (11, 16), (18, 11)):
            p([(x, y), (x + 7, y - 6), (x + 9, y - 4), (x + 9, y + 3),
               (x + 7, y + 5), (x + 6, y - 1), (x + 1, y + 4)], 2)
            ln([(x + 2, y), (x + 6, y - 4)], 3)
    elif key == "guard_sign":
        p([(6, 15), (12, 10), (16, 13), (21, 10), (26, 15), (24, 21),
           (20, 25), (16, 27), (11, 24), (8, 21)], 1)
        ln([(8, 16), (12, 13), (16, 16), (21, 13), (24, 16)], 2, 2)
        ln([(12, 19), (16, 22), (20, 19)], 3, 2)
        p([(14, 8), (16, 5), (18, 8), (16, 11)], 3)
    elif key == "command_sign":
        p([(11, 6), (26, 7), (22, 12), (25, 18), (12, 17)], 1)
        p([(12, 7), (21, 9), (16, 11), (21, 15), (12, 15)], 2, None)
        ln([(10, 6), (9, 25)], 0, 3)
        ln([(10, 7), (10, 23)], 3)
        oval((6, 22, 12, 27), 1)
    elif key == "hunt_mark":
        for coords in (
            [(6, 12), (6, 7), (11, 7)], [(21, 7), (26, 7), (26, 12)],
            [(26, 20), (26, 25), (21, 25)], [(11, 25), (6, 25), (6, 20)],
        ):
            ln(coords, 0, 3)
            ln(coords, 2)
        p([(16, 10), (22, 16), (16, 22), (10, 16)], 2)
        box((14, 14, 17, 17), 0)
        box((15, 14, 16, 15), 3)
    elif key == "fang_mark":
        art.tooth(6, 8, 1)
        art.tooth(25, 8, -1)
        p([(13, 24), (16, 21), (19, 24), (16, 26)], 1)
    elif key == "petal_mark":
        for tip in ((16, 4), (26, 11), (23, 24), (9, 25), (6, 11)):
            petal(tip, (16, 15), 3.8)
        oval((13, 12, 19, 18), 2)
        box((15, 14, 17, 15), 3)
    elif key == "growth_sign":
        ln([(16, 25), (16, 13), (19, 8)], 0, 3)
        ln([(16, 24), (16, 13), (19, 8)], 2)
        petal((5, 11), (16, 18), 3.6)
        petal((25, 6), (17, 13), 3.4)
        p([(7, 25), (13, 22), (20, 22), (26, 25), (22, 27), (10, 27)], 1)
        ln([(10, 25), (17, 25), (21, 24)], 3)
    elif key == "armor_break_sign":
        p([(7, 9), (15, 6), (22, 9), (25, 15), (20, 24), (15, 27), (8, 22), (5, 15)], 1)
        ln([(8, 12), (14, 9), (19, 10)], 2, 2)
        p([(18, 6), (14, 14), (19, 15), (12, 26), (21, 19), (23, 13), (17, 12)], 0, None)
        ln([(18, 8), (15, 13), (20, 14), (15, 21)], 3)
        p([(24, 9), (28, 7), (27, 12)], 2)
    elif key == "magic_break_sign":
        p([(16, 4), (24, 13), (18, 17), (11, 12)], 2)
        p([(9, 15), (15, 18), (13, 25), (5, 21)], 1)
        p([(21, 18), (27, 16), (24, 24), (22, 27), (17, 24)], 1)
        ln([(16, 6), (14, 11), (19, 13)], 3, 2)
        ln([(20, 20), (22, 22), (25, 19)], 2)
    elif key == "slow_sign":
        p([(8, 6), (23, 6), (20, 13), (17, 16), (21, 21), (23, 26),
           (8, 26), (10, 20), (14, 16), (11, 12)], 1)
        p([(11, 8), (20, 8), (18, 11), (15, 13), (12, 11)], 3)
        p([(13, 23), (16, 19), (19, 23), (20, 24), (12, 24)], 2, None)
        ln([(7, 6), (24, 6)], 0, 2)
        ln([(7, 26), (24, 26)], 0, 2)
        art.fleck(15, 15 + frame // 3, 3, 1)
    elif key in ("wither_feather_sign", "feather_blessing"):
        if key == "wither_feather_sign":
            p([(8, 23), (10, 16), (8, 12), (14, 13), (14, 10), (21, 5),
               (24, 7), (24, 12), (20, 17), (17, 17), (16, 21)], 1)
            ln([(7, 26), (14, 20), (18, 12), (22, 9)], 2, 2)
            p([(22, 19), (25, 15), (27, 20), (26, 23), (23, 23)], 2)
        else:
            p([(7, 22), (10, 13), (17, 7), (26, 5), (25, 12),
               (19, 19), (16, 19), (12, 23)], 2)
            ln([(7, 25), (13, 20), (23, 9)], 3, 2)
            ln([(13, 18), (13, 13), (19, 10)], 1)
            p([(22, 23), (24, 19), (26, 23), (24, 26)], 3)
    elif key == "silence_sign":
        p([(6, 13), (12, 8), (18, 10), (26, 8), (24, 14), (26, 21),
           (18, 23), (12, 20), (6, 23), (8, 18)], 1)
        ln([(8, 13), (13, 11), (19, 13), (24, 11)], 2, 2)
        ln([(10, 18), (15, 14), (20, 17), (23, 16)], 0, 2)
        ln([(10, 21), (15, 22)], 2)
        box((19, 19, 20, 20), 3)
    elif key == "charge_sign":
        p([(16, 4), (18, 11), (24, 10), (22, 15), (27, 18), (20, 20),
           (20, 26), (15, 23), (10, 27), (10, 20), (5, 17), (11, 14), (9, 8), (14, 10)], 2)
        p([(17, 8), (13, 16), (18, 16), (14, 23), (21, 14), (16, 14)], 3, None)
    elif key == "armor_sign":
        p([(7, 9), (13, 6), (19, 6), (25, 9), (26, 16),
           (23, 22), (16, 27), (9, 23), (6, 17)], 1)
        for y, left, right in ((11, 8, 23), (16, 8, 24), (21, 10, 21)):
            ln([(left, y), (right, y)], 0, 2)
            ln([(left + 1, y - 2), (right - 1, y - 2)], 2, 2)
            box((15, y - 1, 16, y), 3)
    elif key == "resist_sign":
        p([(16, 5), (25, 10), (25, 20), (16, 27), (7, 21), (7, 11)], 1)
        p([(16, 8), (22, 16), (16, 24), (10, 16)], 2)
        p([(16, 10), (18, 16), (16, 22), (14, 16)], 3, None)
        ln([(8, 12), (11, 14)], 3)
        ln([(23, 18), (20, 20)], 3)
    elif key == "anchor_sign":
        oval((12, 5, 19, 12), 2)
        oval((14, 7, 17, 10), 0)
        ln([(15, 10), (15, 25)], 0, 4)
        ln([(15, 12), (15, 24)], 2, 2)
        ln([(10, 13), (20, 13)], 3, 2)
        p([(5, 17), (10, 19), (9, 21), (13, 24), (18, 24),
           (22, 21), (21, 18), (26, 16), (25, 22), (20, 26), (11, 26), (6, 23)], 2)
    elif key == "grass_blessing":
        for tip, base, width in (((6, 9), (14, 25), 2.3), ((13, 5), (16, 25), 2.6),
                                 ((21, 7), (17, 25), 2.4), ((27, 13), (18, 25), 2.2)):
            petal(tip, base, width)
        ln([(9, 25), (23, 25)], 3, 2)
    elif key == "disarm_sign":
        p([(7, 23), (11, 17), (14, 19), (11, 26)], 2)
        ln([(7, 16), (15, 23)], 0, 3)
        p([(13, 17), (21, 6), (26, 4), (24, 11), (20, 15)], 2)
        ln([(17, 15), (23, 7)], 3)
        ln([(5, 7), (26, 26)], 0, 4)
        ln([(5, 7), (26, 26)], 1, 2)
    elif key == "milk_mark":
        p([(16, 5), (19, 9), (20, 13), (24, 19), (24, 23), (21, 26),
           (11, 26), (8, 23), (8, 19), (12, 13), (13, 9)], 2)
        p([(11, 19), (13, 15), (16, 14), (16, 21), (20, 24), (12, 23)], 3, None)
        art.fleck(21, 21, 1, 2)
    elif key == "grapple_mark":
        for shift in (0, 5):
            p([(6+shift, 25), (6+shift, 21), (11+shift, 16), (19+shift, 12),
               (21+shift, 7), (24+shift, 6), (24+shift, 12), (18+shift, 17),
               (11+shift, 21), (11+shift, 25)], 1)
            ln([(8+shift, 23), (12+shift, 18), (18+shift, 15), (22+shift, 10)], 2, 2)
        box((13, 13, 15, 14), 3)
    elif key == "leaf_assist":
        petal((7, 10), (18, 22), 3.5)
        petal((24, 7), (17, 22), 4.4, 2)
        ln([(13, 26), (17, 22), (19, 17)], 2, 2)
        p([(24, 19), (27, 16), (29, 20), (26, 24)], 3)
    elif key == "cleanse_sign":
        p([(16, 5), (19, 12), (26, 16), (19, 19), (16, 27), (13, 20),
           (6, 16), (13, 13)], 2)
        p([(16, 11), (17, 15), (21, 16), (17, 17), (16, 21),
           (15, 17), (11, 16), (15, 15)], 3, None)
        ln([(6, 10), (8, 8), (10, 8)], 1, 2)
        ln([(22, 25), (25, 24), (26, 22)], 1, 2)
    elif key == "tide_mark":
        p([(5, 20), (10, 17), (12, 11), (17, 7), (22, 7), (26, 10), (27, 14),
           (23, 13), (19, 15), (20, 19), (26, 21), (26, 24), (9, 25)], 1)
        ln([(7, 21), (13, 18), (15, 12), (19, 9), (23, 10)], 2, 2)
        ln([(17, 15), (17, 19), (21, 22), (25, 22)], 3)
    elif key == "weakness_sign":
        p([(5, 11), (9, 10), (13, 15), (15, 12), (18, 17), (26, 19),
           (24, 16), (27, 15), (29, 23), (20, 25), (20, 22),
           (16, 21), (13, 18), (11, 21)], 1)
        ln([(7, 12), (12, 18), (15, 15), (18, 19), (25, 21)], 2, 2)
    elif key == "taunt_sign":
        p([(6, 12), (12, 12), (21, 6), (24, 8), (24, 22), (21, 23),
           (12, 18), (6, 18)], 1)
        p([(14, 13), (21, 8), (21, 20), (14, 17)], 2, None)
        p([(10, 18), (14, 19), (12, 25), (8, 25)], 2)
        ln([(26, 11), (28, 9)], 3, 2)
        ln([(26, 17), (29, 18)], 3, 2)
    elif key == "coin_sign":
        width = [3, 5, 8, 9, 8, 6, 4, 2][frame]
        center = (16, [22, 20, 18, 15, 13, 11, 9, 8][frame])
        x, y = center
        oval((x-width, y-7, x+width, y+7), 1)
        oval((x-width+1, y-7, x+width-1, y+5), 2)
        if width >= 5:
            oval((x-width+3, y-4, x+width-3, y+3), 1)
            p([(x, y-4), (x+2, y-1), (x, y+2), (x-2, y-1)], 3, None)
        art.fleck(x-width+2, y-3, 3, 1, 2)
    else:
        raise ValueError(key)


def status_frame(key: str, frame: int, size, pivot):
    art = Pigment(size, STATUS_PIGMENTS[key])
    status_icon(art, key, frame)
    art.dry_brush(key, 11)
    if key == "coin_sign":
        if frame in (1, 2, 3, 4, 5):
            art.fleck([0, 8, 5, 6, 25, 26][frame], [0, 16, 13, 11, 8, 6][frame], 3, 2, 2)
        if frame == 7:
            art.image.putalpha(art.image.getchannel("A").point(lambda value: value // 3))
        return art.image
    # A few dry-pigment grains drift around the readable glyph, never over its outline.
    seed = sum(key.encode()) % 8
    phase = (frame + seed) % 8
    positions = [(15, 3), (27, 6), (28, 14), (27, 24), (16, 28), (5, 24), (3, 15), (6, 6)]
    x, y = positions[phase]
    if art.image.getpixel((x, y))[3] == 0:
        art.fleck(x, y, 2 + (frame % 2), 2 if phase % 2 else 1)
    # Keep the visual anchor steady while the top-accent catches the light.
    interior = [(x, y) for y in range(6, 24) for x in range(6, 26)
                if art.image.getpixel((x, y))[3] and art.image.getpixel((x, y - 1))[3]]
    if interior:
        x, y = interior[(phase * max(1, len(interior) // 8) + 3) % len(interior)]
        art.fleck(x, y, 3, 1)
    return art.image


def radial(center, radius, angle):
    return round(center[0] + math.cos(angle) * radius), round(center[1] + math.sin(angle) * radius)


class Facet:
    def __init__(self, art, center, distance, angle):
        self.art = art
        self.x, self.y = radial(center, distance, angle)
        self.c, self.s = math.cos(angle), math.sin(angle)

    def xy(self, point):
        x, y = point
        return round(self.x - self.s * x + self.c * y), round(self.y + self.c * x + self.s * y)

    def fill(self, points, tint=1, outline=0):
        self.art.polygon([self.xy(point) for point in points], tint, outline)

    def stroke(self, points, tint=2, width=1):
        self.art.line([self.xy(point) for point in points], tint, width)

    def dot(self, point, tint=2, width=2):
        self.art.fleck(*self.xy(point), tint, width)


def paint_shield_facet(key, facet, index, frame):
    fill, line, dot = facet.fill, facet.stroke, facet.dot
    if key == "bamboo_shield":
        for x, height in ((-7, 6), (-3, 8), (1, 7), (5, 5)):
            fill([(x, -5), (x+3, -5), (x+4, height), (x+1, height+1)], 2)
            line([(x+1, -3), (x+3, height-1)], 3)
        fill([(-9, -2), (8, -1), (8, 2), (-7, 1)], 1)
        line([(-7, 0), (-2, 1), (4, 0), (8, 1)], 2)
        dot((index % 4, 4), 0, 1)
    elif key == "earth_shield":
        fill([(-10,-6), (-7,-9), (0,-7), (6,-8), (10,-2), (8,3), (6,6), (-5,7), (-9,2)])
        fill([(-7,-5), (-3,-7), (6,-5), (7,-2), (2,0), (-6,1)], 2, None)
        line([(-8, 1), (-4, 2), (0, 1), (4, 4), (7, 3)], 0)
        dot((-5, -4), 3, 3)
        dot((2, 4), 2)
    elif key == "ice_shield":
        fill([(-9,-3), (-7,-7), (0,-9), (8,-3), (10,4), (3,8), (-4,6)])
        fill([(-6,-6), (0,-8), (3,-1), (-4,3)], 2, None)
        fill([(0,-8), (7,-4), (9,3), (3,-1)], 3, None)
        fill([(-4,3), (3,-1), (9,3), (3,6)], 2, None)
        line([(-4,3), (3,-1), (7,1)], 3)
    elif key == "wood_shield":
        fill([(-9,-6), (-6,-7), (4,-8), (9,-5), (8,-1), (10,3), (7,7), (2,5),
              (-5,6), (-9,3)])
        for y in (-5, -1, 3):
            line([(-7,y+1), (-1,y), (3,y+1), (7,y-1)], 2, 2)
        line([(-7, 0), (-3, -3), (-6, -5)], 0, 2)
        line([(1, 3), (4, 1), (8, 2)], 3)
    elif key == "leaf_shield":
        for tip, base, width, tone in (((-11, -5), (3, 3), 4.5, 1), ((8, 7), (-2,-2), 4.5, 2)):
            facet.art.petal(facet.xy(tip), facet.xy(base), width, tone)
    elif key == "guard_arc":
        fill([(-9,-4), (-6,-7), (3,-7), (10,-2), (8,5), (4,7), (-6,4)])
        fill([(-7,-3), (-5,-6), (2,-6), (5,-2), (3,1), (-4,0)], 2, None)
        line([(-6,1), (0,3), (6,3), (8,1)], 2, 2)
        line([(-5,-5), (2,-5), (5,-3)], 3)
    elif key == "sand_guard":
        fill([(-12,-3), (-7,-7), (-1,-7), (5,-5), (11,-1), (8,3), (2,2),
              (-1,4), (-8,3)], 1, None)
        line([(-12,-1), (-7,-5), (-2,-6), (3,-4), (8,-2)], 2, 3)
        line([(-8,2), (-3,1), (0,-1), (5,1)], 0)
        dot((6, 4), 2)
        dot((-8, -7), 3, 1)
    elif key == "wool_guard":
        fill([(-10,-1), (-11,-4), (-7,-7), (-4,-6), (0,-9), (4,-7), (5,-5),
              (9,-6), (12,-3), (11,1), (8,4), (4,3), (0,6), (-4,4), (-8,4)])
        line([(-8,-3), (-6,-5), (-2,-4), (0,-6), (4,-4)], 3, 2)
        line([(1,2), (4,-1), (8,0), (10,-2)], 2, 2)
    elif key == "shell_guard":
        fill([(-9,-4), (-6,-7), (1,-8), (9,-3), (10,2), (6,6), (-5,6), (-9,2)])
        fill([(-6,-4), (1,-6), (6,-4), (8,1), (2,4), (-5,3), (-7,1)], 2, None)
        fill([(-3,-3), (1,-5), (5,-2), (6,0), (1,2), (-5,1)], 1)
        line([(-7,0), (-5,-3), (1,-6)], 3)
    elif key == "embrace_arc":
        fill([(-10, -3), (-8, -7), (-2, -7), (5, -5), (11, 1), (7, 5), (1, 3),
              (-1, 1), (-6, 3), (-10, 0)])
        line([(-8,-4), (-4,-5), (0,-4), (5,-1), (7,1)], 2, 3)
        line([(-8,0), (-4,-1), (-2,1), (0,2)], 3)
        dot((7, 3), 2, 3)
    if (frame + index * 3) % 8 == 0:
        dot((1, -4), 3, 3)


def shield_frame(key, frame, size, pivot, direction):
    art = Pigment(size, SHIELD_PIGMENTS[key])
    radius = min(pivot) - 13
    direction_angle = TAU * direction / 8
    wobble = math.sin(frame * TAU / 8)
    if key == "guard_arc":
        angles = [direction_angle + offset for offset in (-1.13, -.58, 0.0, .58, 1.13)]
        radius += 3
    elif key in ("wool_guard", "embrace_arc"):
        angles = [math.radians(offset) for offset in (18, 49, 80, 109, 140, 171, 203, 339)]
        if key == "embrace_arc":
            angles = [math.radians(offset) for offset in (31, 62, 94, 124, 155, 213, 267, 324)]
    elif key == "ice_shield":
        angles = [math.radians(offset) for offset in (17, 75, 132, 192, 252, 313)]
        radius += 1
    elif key == "sand_guard":
        angles = [TAU * j / 9 + .16 for j in range(9)]
    else:
        offset = {"earth_shield": .25, "bamboo_shield": .01, "wood_shield": .35,
                  "leaf_shield": .21, "shell_guard": .07}[key]
        angles = [TAU * j / 8 + offset for j in range(8)]
    for index, angle in enumerate(angles):
        nudge = round(math.cos(angle * 2 + frame * TAU / 8))
        facet = Facet(art, pivot, radius + nudge, angle + wobble * 0.024)
        paint_shield_facet(key, facet, index, frame)
    art.dry_brush(key, 53)
    for j in range(4 if key != "guard_arc" else 3):
        index = (frame + 2 * j) % len(angles)
        angle = angles[index] + (.16 if j % 2 else -.14)
        x, y = radial(pivot, radius + 5 + (j % 3), angle)
        art.fleck(x, y, 2 + (j % 2), 2 if j % 2 else 1)
    return art.image


def paint_arc(art, pivot, radius, start, length, tone, width, ellipse=1.0):
    points = []
    for index in range(13):
        angle = start + length * index / 12
        x = round(pivot[0] + math.cos(angle) * radius)
        y = round(pivot[1] + math.sin(angle) * radius * ellipse)
        points.append((x, y))
    art.line(points, tone, width)
    return points


def charge_frame(key, frame, size, pivot):
    phase = frame * TAU / 8
    if key == "moon_charge":
        art = Pigment(size, "iris")
        for index in range(3):
            angle = phase + index * TAU / 3
            arc = paint_arc(art, pivot, 25 + (index % 2), angle, .71, 0, 3)
            art.line(arc[:-1], 2, 2)
            art.fleck(*arc[1], 3, 2)
        crescent = Facet(art, pivot, 22, phase)
        crescent.fill([(-10,4), (-9,-1), (-5,-6), (1,-8), (7,-5), (10,0),
                       (9,4), (6,1), (1,-1), (-3,-1), (-7,1)], 2)
        crescent.stroke([(-9,2), (-6,-3), (0,-5), (6,-3), (8,0)], 3)
        for shift in (1, 3, 5):
            x, y = radial(pivot, 19 + shift % 3, phase + shift * .8)
            art.polygon([(x-2,y), (x,y-2), (x+2,y), (x,y+2)], 3 if shift == 3 else 2)
    else:
        art = Pigment(size, "tide")
        for index in range(4):
            angle = index * TAU / 4 - .32
            radius = 26 + round(3 * math.sin(phase + index * .8))
            arc = paint_arc(art, pivot, radius, angle, .78, 0, 5, .79)
            art.line(arc[1:-1], 1, 4)
            art.line(arc[2:-2], 2, 2)
            far = paint_arc(art, pivot, radius + 7, angle + .17, .48, 1, 2, .79)
            art.fleck(*far[(frame + index) % 10 + 1], 3)
        for index in range(3):
            offset = math.sin(phase + index * .4)
            x, y = pivot[0] + round(3 * offset), pivot[1] - 11 + index * 10
            art.line([(x-8,y), (x-3,y-2), (x,y+1), (x+4,y-1), (x+8,y+1)], 0, 3)
            art.line([(x-6,y), (x-3,y-1), (x,y+1), (x+4,y-1), (x+6,y)], 2)
    art.dry_brush(key, 13)
    return art.image


def render_atlas(key: str, descriptor: dict, directions: list[str]) -> Image.Image:
    size = tuple(descriptor["frame_size"])
    pivot = tuple(descriptor["pivot"])
    width, height = size
    row_count = len(directions) if descriptor["directional"] else 1
    atlas = Image.new("RGBA", (width * 8, height * row_count))
    for row in range(row_count):
        frames = []
        for frame in range(8):
            if key in SHIELD_PIGMENTS:
                exposure = shield_frame(key, frame, size, pivot, row)
            elif key in STATUS_PIGMENTS:
                exposure = status_frame(key, frame, size, pivot)
            else:
                exposure = charge_frame(key, frame, size, pivot)
            bounds = exposure.getbbox(alpha_only=True)
            if not bounds or bounds[0] < 1 or bounds[1] < 1 or bounds[2] >= width or bounds[3] >= height:
                raise ValueError(f"{key} row {row} pose {frame}: empty or clipped at {bounds}")
            atlas.paste(exposure, (frame * width, row * height))
            frames.append(exposure.tobytes())
        if len(set(frames)) != 8:
            raise ValueError(f"{key} row {row}: repeated exposures")
    return atlas


def save_review(montage_rows):
    cols, cell_width, cell_height = 8, 143, 121
    rows = math.ceil(len(montage_rows) / cols)
    view = Image.new("RGB", (cols * cell_width, rows * cell_height), "#555b4d")
    draw = ImageDraw.Draw(view)
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/consola.ttf", 11)
    except OSError:
        font = ImageFont.load_default()
    for index, (key, exposure) in enumerate(montage_rows):
        x, y = (index % cols) * cell_width, (index // cols) * cell_height
        draw.rectangle((x+4, y+4, x+cell_width-5, y+105), fill="#7d8067", outline="#666b59")
        width, height = exposure.size
        zoom = 3 if max(width, height) <= 32 else 1
        crop = exposure.resize((width * zoom, height * zoom), Image.Resampling.NEAREST)
        view.paste(crop, (x+(cell_width-crop.width)//2, y+(108-crop.height)//2), crop)
        draw.text((x+8, y+108), key, fill="#eee6d0", font=font)
    view.save(HERE / "animal_shield_status_review.png")


def main():
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    categories = {"shield", "status", "charge", "settlement"}
    descriptors = {key: value for key, value in manifest["effects"].items() if value["category"] in categories}
    STAGED.mkdir(exist_ok=True)
    review, audit = [], {}
    for key, descriptor in descriptors.items():
        atlas = render_atlas(key, descriptor, manifest["directions"])
        destination = STAGED / f"{key}.png"
        atlas.save(destination, optimize=True)
        width, height = descriptor["frame_size"]
        preview = atlas.crop((3 * width, 0, 4 * width, height))
        review.append((key, preview))
        audit[key] = {
            "atlas_size": list(atlas.size),
            "frames": 8,
            "rows": 8 if descriptor["directional"] else 1,
            "alpha_pixels_sample": preview.getchannel("A").histogram()[0],
            "sha256": hashlib.sha256(destination.read_bytes()).hexdigest(),
        }
    save_review(review)
    (HERE / "shield_status_qa.json").write_text(json.dumps(audit, indent=2) + "\n", encoding="utf-8")
    print(f"Verified {len(audit)} RGBA atlases with eight distinct, non-clipped frames per row.")


if __name__ == "__main__":
    main()
