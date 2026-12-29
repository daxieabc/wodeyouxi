"""Native-resolution pixel-gouache payload and ground effect drawings."""

from math import cos, pi, sin, tau
from pathlib import Path
import json

from PIL import Image, ImageColor, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MANIFEST = json.loads((ROOT / "assets/effects/animal_combat/manifest.json").read_text(encoding="utf-8"))
OUT = HERE / "staged"

# Pigments progress from a cool side shadow through body and dry highlight.
PALETTES = {
    "water": ("#3c5b67", "#5e8a96", "#8db9ba", "#d5e6d9"),
    "velvet": ("#504350", "#746272", "#9f8ba3", "#e2c7c5"),
    "voice": ("#795b47", "#af7c58", "#dab17c", "#efe0aa"),
    "frost": ("#536b76", "#89a7ae", "#c5d7d7", "#ebeee3"),
    "snow": ("#82969e", "#a5babe", "#d3dfdc", "#f4efe3"),
    "crow": ("#393f49", "#535d67", "#737e87", "#a3adb1"),
    "rooster": ("#6e4b46", "#a66d55", "#c99168", "#e7c48d"),
    "green_feather": ("#506554", "#6d8664", "#a0b480", "#d4c99a"),
    "moon": ("#716b84", "#9998ae", "#bfbed0", "#f5e8d3"),
    "white": ("#8b8d87", "#b3b7aa", "#d6d9c6", "#f6eee0"),
    "stone": ("#655e59", "#827969", "#a29b83", "#d6c5a9"),
    "acorn": ("#604b3e", "#85644c", "#b58e5e", "#ead1a0"),
    "bark": ("#635345", "#8e7053", "#b88d63", "#debe88"),
    "pod": ("#625641", "#807957", "#ae9f6f", "#e4cd91"),
    "leaf": ("#496052", "#688766", "#98ae76", "#d4dc9d"),
    "gold": ("#7d6944", "#aa864e", "#d5aa62", "#ecda99"),
    "saliva": ("#777d62", "#a6ac76", "#c7c892", "#e4e2aa"),
    "earth": ("#635045", "#866852", "#a88669", "#d2b08b"),
    "milk": ("#a79984", "#c3b69a", "#e1d4b5", "#f4ebd7"),
    "tongue": ("#77565a", "#a96d71", "#c78c89", "#ecd0af"),
    "sonic": ("#516876", "#7b93a4", "#9ab5be", "#e0d9c9"),
    "quill": ("#604e50", "#7f6661", "#b59272", "#e0bd91"),
    "sand": ("#795b4d", "#a98160", "#cda97e", "#ead6a8"),
}

# Recognition at game size depends on preserving each role's silhouette.
PAYLOADS = {
    "water_orb": ("orb", "water"), "velvet_orb": ("velvet", "velvet"),
    "voice_orb": ("voice", "voice"), "frost_shard": ("crystal", "frost"),
    "snowball": ("snow", "snow"), "crow_feather": ("feather", "crow"),
    "rooster_feather": ("feather", "rooster"), "green_feather": ("feather", "green_feather"),
    "moon_feather": ("feather", "moon"), "white_feather": ("feather", "white"),
    "pebble": ("pebble", "stone"), "acorn": ("acorn", "acorn"),
    "wood_chip": ("wood", "bark"), "seed_pod": ("pod", "pod"),
    "leaf_water_orb": ("leaf_orb", "water"), "leaf_bolt": ("leaf", "leaf"),
    "gold_leaf": ("ginkgo", "gold"), "saliva": ("saliva", "saliva"),
    "earth_clod": ("earth", "earth"), "milk_drop": ("milk", "milk"),
    "tongue_tip": ("tongue", "tongue"), "water_drop": ("drop", "water"),
    "sonic_drop": ("sonic", "sonic"), "quill": ("quill", "quill"),
    "sand_orb": ("sand", "sand"), "water_wave": ("wave", "water"),
}


class Pixels:
    """Stamp native-grid pigment shapes with x pointing along flight."""

    def __init__(self, size, pivot, palette, rotation=0.0):
        self.image = Image.new("RGBA", size)
        self.draw = ImageDraw.Draw(self.image)
        self.x, self.y = pivot
        self.pigments = tuple(ImageColor.getrgb(color) for color in PALETTES[palette])
        self.u, self.v = cos(rotation), sin(rotation)

    def color(self, index, alpha):
        return self.pigments[index] + (alpha,)

    def point(self, x, y):
        return round(self.x + x * self.u - y * self.v), round(self.y + x * self.v + y * self.u)

    def polygon(self, points, shade, alpha=255):
        self.draw.polygon([self.point(x, y) for x, y in points], fill=self.color(shade, alpha))

    def line(self, points, shade, width=1, alpha=255):
        self.draw.line([self.point(x, y) for x, y in points], fill=self.color(shade, alpha), width=width)

    def cluster(self, x, y, shade, w=2, h=2, alpha=255):
        # Small stepped patches make dry pigments readable at native scale.
        px, py = self.point(x, y)
        self.draw.rectangle((px, py, px + w - 1, py + h - 1), fill=self.color(shade, alpha))

    def oval(self, x, y, rx, ry, shade, alpha=255):
        points = [(x + rx * cos(i * tau / 24), y + ry * sin(i * tau / 24)) for i in range(24)]
        self.polygon(points, shade, alpha)


def dust(p, phase, x, y, spread=4.0, shade=2):
    """Two restrained breadcrumb-sized marks follow the same closed cycle."""
    p.cluster(x + cos(phase) * spread, y + sin(phase) * 2.0, shade, 2, 1, 128)
    p.cluster(x - 3.0 + sin(phase) * 2.0, -y * .65 + cos(phase) * 2.0, shade, 1, 1, 104)


def gemstone(p, phase):
    p.polygon([(-12, 3), (-6, -6), (0, -7), (4, -10), (12, -2), (5, 5), (-2, 8), (-6, 6)], 0)
    p.polygon([(-10, 2), (-4, -5), (3, -7), (4, -9), (10, -2), (-1, 2)], 2)
    p.polygon([(-10, 3), (-1, 2), (10, -2), (4, 5), (-2, 7)], 1)
    p.polygon([(-4, -5), (3, -6), (7, -3), (0, -3)], 3)
    p.line([(-8, 4), (-1, 2), (4, 0)], 2)
    dust(p, phase, -12, -4, 2.5, 2)


def feather(p, phase, variant):
    width, vane = {
        "crow": (11, 4.4), "rooster": (11, 6.0), "green_feather": (12, 5.8),
        "moon": (13, 5.7), "white": (13, 6.6),
    }[variant]
    flutter = sin(phase) * 1.7
    p.polygon([(-width-2, 4), (-width+2, 1), (-width+1, -3), (-5, -vane+1), (2, -vane+flutter),
               (8, -vane+2+flutter), (width, -3+flutter), (width-1, 1+flutter),
               (6, 4+flutter), (3, 2+flutter), (-1, 5), (-3, 2), (-7, 4), (-9, 2)], 0)
    p.polygon([(-width+2, 1), (-width+2, -2), (-5, -vane+1), (2, -vane+1+flutter), (8, -vane+3+flutter),
               (width-1, -3+flutter), (8, -1+flutter), (1, 1), (-3, 3), (-7, 2)], 1)
    p.polygon([(-6, -2), (1, -vane+2+flutter), (7, -vane+3+flutter), (width-2, -3+flutter), (1, -1), (-3, 0)], 2)
    p.line([(-width-2, 4), (-6, 2), (0, 0), (6, -2+flutter), (width-2, -3+flutter)], 3)
    for offset in (-3, 2, 6):
        p.line([(offset, -1), (offset-2, -vane+3+flutter)], 3, alpha=155)
    p.cluster(4 + 3 * cos(phase), -vane + 2 + 1.5 * sin(phase), 3, 2, 1, 185)
    if variant in ("moon", "white"):
        dust(p, phase, -12, -3, 3.0, 3)


def wet(p, phase, material):
    bob = sin(phase)
    if material in ("drop", "milk", "saliva", "sonic"):
        oval_width = 7 if material == "milk" else 8
        top = -6.4 if material == "saliva" else -7.2
        p.polygon([(-12, -2+bob), (-8, -1+bob), (-4, top+2), (2, top), (6, top+2),
                   (oval_width, -2), (oval_width, 2), (5, 6), (0, 8), (-5, 5), (-8, 2)], 0)
        p.polygon([(-10, -1+bob), (-6, 0), (-3, top+2), (2, top+1), (6, -4),
                   (oval_width-1, 0), (4, 5), (0, 7), (-5, 4)], 2)
        p.polygon([(-5, 4), (0, 7), (4, 5), (oval_width-1, 1), (3, 3), (-3, 3)], 1)
        p.line([(-3, -4), (1, -5), (4, -4), (5, -2)], 3, 2)
        dust(p, phase, -12, -3.0, 2.0)
        if material == "saliva":
            for x, y in [(-2, 0), (2, 2), (0, 4)]:
                p.cluster(x, y + bob, 3, 2, 1, 170)
        if material == "sonic":
            p.line([(8, -6), (11, -4), (12, 0), (11, 4), (8, 6)], 2, 1, 190)
            p.line([(12, -5), (15, -2), (15, 2), (13, 5)], 3, 1, 105)
        return
    stretch = .65 * bob
    p.oval(0, .4, 9.7 + stretch, 8.7 - stretch, 0)
    p.oval(.3, -.5, 8.4 + stretch, 7.5 - stretch, 1)
    p.polygon([(-7, 1), (-6, -4), (-3, -7), (2, -7), (6, -4), (7, 0), (3, 2), (-2, 1)], 2)
    p.line([(-7, 1), (-4, 5), (0, 6), (5, 4), (7, 2)], 2, 1, 175)
    p.line([(-5, -3 + bob), (-3, -5 + bob), (1, -5), (3, -4)], 3, 2)
    dust(p, phase, -12, 3, 2.5)
    if material == "leaf_orb":
        p.polygon([(-7, 1), (-2, -3), (2, -1), (6, -4), (5, 1), (2, 4), (-3, 4)], 0)
        p.draw.polygon([p.point(x, y) for x, y in [(-6, 1), (-2, -2), (2, 0), (5, -3), (4, 1), (2, 3), (-3, 3)]],
                       fill=(178, 191, 135, 255))
        p.line([(-5, 2), (-2, 1), (1, 1), (4, -2)], 3)


def packed(p, phase, material):
    spread = sin(phase) * .7
    if material == "snow":
        p.polygon([(-10, -1), (-8, -5), (-4, -7), (-1, -9), (4, -8), (7, -6), (9, -3), (10, 2), (8, 6),
                   (3, 8), (-3, 8), (-7, 6), (-9, 3)], 0)
        p.polygon([(-9, -1), (-6, -6), (-1, -8), (4, -7), (8, -4), (9, 1), (5, 6),
                   (-1, 7), (-6, 4)], 2)
        p.polygon([(-8, 1), (-4, 4), (1, 3), (5, 4), (8, 2), (6, 6), (2, 7), (-3, 7), (-7, 4)], 1)
        p.polygon([(-5, -4), (-1, -7), (2, -7), (5, -5), (1, -4), (-2, -3)], 3)
        p.cluster(3 + 3 * cos(phase), -4 + 2 * sin(phase), 3, 2, 2)
        dust(p, phase, -10, 2, 3, 2)
    elif material == "pebble":
        p.polygon([(-8, 2), (-7, -2), (-4, -5), (1, -6), (6, -4), (7, 0), (5, 5), (0, 6), (-4, 5)], 0)
        p.polygon([(-6, 1), (-4, -4), (0, -5), (5, -3), (6, 0), (3, 2), (-3, 3)], 2)
        p.polygon([(-5, 3), (-2, 2), (4, 2), (6, 0), (4, 4), (0, 5), (-4, 4)], 1)
        p.line([(-4, -2), (-1, -4), (2, -3)], 3, 2)
        dust(p, phase, -9, 1, 2.8, 2)
    else:
        body = [(-11, 1), (-9, -5), (-5, -5), (-3, -8), (3, -8), (7, -6), (9, -3),
                (11, -1), (9, 4), (5, 4), (3, 8), (-3, 7), (-7, 5)]
        if material == "sand":
            body = [(-10, 1), (-9, -4), (-5, -7), (0, -8), (6, -7), (10, -3),
                    (11, 0), (8, 5), (3, 7), (-3, 7), (-8, 4)]
        p.polygon(body, 0)
        p.polygon([(-9, 0), (-6, -4), (-3, -4), (0, -7), (4, -7), (8, -4),
                   (9, 0), (5, 2), (-2, 2), (-6, 4)], 2)
        p.polygon([(-8, 2), (-3, 2), (2, 3), (8, 0), (8, 4), (3, 6), (-3, 6), (-6, 4)], 1)
        for x, y in [(-5,-2),(1,-4),(5,-3),(-3,4),(4,2)]:
            p.cluster(x + spread, y, 3, 2 if material == "earth" else 1, 1, 210)
        dust(p, phase, -12, 3, 3, 2 if material == "earth" else 3)


def wooden(p, phase, material):
    if material == "acorn":
        p.polygon([(-12, 0), (-10, -2), (-8, -2), (-7, -6), (-1, -7), (4, -6), (8, -3),
                   (10, 0), (7, 4), (2, 6), (-3, 7), (-7, 5), (-8, 2)], 0)
        p.polygon([(-3, -5), (3, -5), (7, -3), (9, 0), (6, 3), (1, 5), (-4, 4)], 2)
        p.polygon([(-8, -2), (-6, -6), (-2, -6), (0, -3), (-1, 0), (-2, 4), (-4, 6), (-7, 4)], 1)
        p.line([(-6, -4), (-4, -4), (-2, -2), (-3, 1), (-4, 3)], 2)
        p.line([(0, -4), (3, -4), (6, -2)], 3, 2)
        p.cluster(-5 + sin(phase) * 1.5, -3 + cos(phase) * 2, 3, 2, 1)
    elif material == "wood":
        p.polygon([(-11, 4), (-7, -3), (-2, -4), (4, -7), (10, -5), (8, -2), (12, -2),
                   (8, 1), (4, 2), (0, 6), (-5, 6), (-6, 4)], 0)
        p.polygon([(-9, 4), (-6, -2), (-1, -3), (4, -6), (8, -5), (6, -2), (10, -2), (5, 0), (2, 1), (-1, 4)], 2)
        p.polygon([(-9, 4), (-2, 3), (4, 0), (10, -2), (6, 1), (3, 2), (-1, 5), (-5, 5)], 1)
        p.line([(-7, 2), (-3, 0), (2, -2), (6, -4)], 3, 2)
        p.line([(-5, 3), (1, 1), (6, -2)], 0)
        dust(p, phase, -12, 4, 2.5, 3)
    else:
        p.polygon([(-11, 4), (-8, 1), (-7, -2), (-4, -6), (1, -6), (6, -4),
                   (10, -1), (12, 1), (6, 4), (0, 6), (-4, 6), (-7, 3)], 0)
        p.polygon([(-7, 1), (-4, -5), (1, -5), (6, -3), (10, 0), (6, 3), (0, 4), (-4, 4)], 2)
        p.polygon([(-7, 1), (-2, 1), (4, 1), (10, 0), (6, 4), (-1, 5), (-4, 4)], 1)
        p.line([(-6, 1), (-2, -1), (2, 0), (7, 0)], 3)
        p.cluster(-2 + 3 * sin(phase), -3 + cos(phase), 3, 2, 1)
        p.cluster(3, 2, 0, 2, 1)


def leaves(p, phase, profile):
    sway = sin(phase) * 1.4
    if profile == "ginkgo":
        p.polygon([(-13, 4), (-6, 0), (-6, -4+sway), (-3, -7+sway), (2, -10+sway), (7, -9+sway),
                   (7, -7+sway), (11, -8+sway), (13, -4+sway), (13, 1+sway), (9, 5+sway),
                   (3, 6+sway), (-3, 5), (-6, 2), (-10, 4)], 0)
        p.polygon([(-5, 0), (-4, -4+sway), (0, -7+sway), (5, -8+sway), (6, -6+sway), (10, -7+sway),
                   (12, -4+sway), (11, 1+sway), (7, 4+sway), (2, 5+sway), (-3, 3)], 2)
        p.line([(-10, 3), (-4, 1), (2, -2), (7, -5+sway)], 3, 2)
        p.line([(-3, 1), (1, 2), (8, 2+sway)], 1)
        p.line([(0, -1), (3, -4), (4, -7+sway)], 3)
    else:
        p.polygon([(-13, 2), (-8, 0), (-7, -4), (-2, -8+sway), (5, -7+sway), (10, -5+sway),
                   (13, -5+sway), (10, 0+sway), (7, 3+sway), (2, 6), (-4, 5), (-7, 2)], 0)
        p.polygon([(-7, 0), (-5, -4), (-2, -7+sway), (5, -6+sway), (9, -4+sway), (11, -4+sway),
                   (7, 1+sway), (2, 4), (-3, 4)], 2)
        p.polygon([(-7, 0), (0, -2), (11, -4+sway), (7, 1+sway), (2, 5), (-4, 4)], 1)
        p.line([(-11, 2), (-6, 0), (0, -2), (5, -3), (10, -4+sway)], 3, 2)
        p.line([(-1, -2), (-3, -4), (-3, -5+sway)], 3)
        p.line([(2, -2), (0, 1), (-2, 3)], 2, 2)
    p.cluster(3 + cos(phase) * 3, -3 + 2 * sin(phase), 3, 2, 1, 183)


def draw_payload(s, pivot, key, angle, frame):
    phase = frame * tau / 8
    profile, palette = PAYLOADS[key]
    p = Pixels(s, pivot, palette, angle)
    if profile in ("orb", "leaf_orb", "drop", "milk", "saliva", "sonic"):
        wet(p, phase, profile)
    elif profile == "feather":
        feather(p, phase, palette)
    elif profile == "crystal":
        gemstone(p, phase)
    elif profile in ("snow", "pebble", "earth", "sand"):
        packed(p, phase, profile)
    elif profile in ("acorn", "wood", "pod"):
        wooden(p, phase, profile)
    elif profile in ("leaf", "ginkgo"):
        leaves(p, phase, profile)
    elif profile in ("velvet", "voice"):
        pulse = sin(phase) * 1.1
        p.oval(-.5, 0, 8.7 + pulse * .45, 8.0, 0)
        p.oval(0, -.6, 7.4, 6.8, 1)
        if profile == "velvet":
            for i in range(3):
                orbit = phase * .33 + i * tau/3
                x, y = cos(orbit) * 3.2, sin(orbit) * 3.1
                p.oval(x, y, 4.2, 3.4, 2, 245)
                p.cluster(x-1, y-1, 3, 3, 1, 192)
            p.oval(-.8, .8, 1.8, 1.6, 0, 204)
            dust(p, phase, -11, 1, 2.2)
        else:
            p.polygon([(-7, 1), (-3, -5), (2, -5), (6, -2), (5, 3), (0, 4), (-3, 2)], 2)
            p.line([(-5, 2), (-2, -1), (1, -2), (4, -1)], 3, 2)
            for i in range(2):
                x = 6.0 + 3.5*i + pulse
                p.line([(x-1.5, -7+i), (x+1.0, -4+i), (x+1.9, 0), (x+1.0, 4-i), (x-1.5, 7-i)], 3-i, 2-i, 230-i*60)
            dust(p, phase, -12, 1, 2.1)
    elif profile == "tongue":
        curl = 1.7 * sin(phase)
        p.polygon([(-13, -2), (-8, -3), (-5, -2), (-2, -5), (3, -6), (8, -7+curl),
                   (11, -4+curl), (12, 0+curl), (9, 4+curl), (5, 4), (0, 4),
                   (-3, 3), (-9, 2), (-13, 1)], 0)
        p.polygon([(-11, -1), (-6, -2), (-2, -4), (3, -5), (8, -6+curl),
                   (10, -3+curl), (11, 0+curl), (8, 3+curl), (4, 3), (-1, 2), (-6, 2)], 2)
        p.line([(-8, 1), (-3, 0), (1, -1), (4, -2), (9, -2+curl)], 1, 2)
        p.line([(3, -4), (6, -4+curl), (8, -4+curl)], 3, 2)
        p.cluster(4+3*cos(phase), 1+sin(phase), 3, 1, 1, 220)
    elif profile == "quill":
        p.polygon([(-13, 1), (-11, -3), (-8, -5), (-4, -4), (2, -3), (10, -2), (14, 0),
                   (8, 2), (2, 3), (-5, 4), (-9, 4)], 0)
        p.polygon([(-12, 0), (-9, -3), (-5, -3), (1, -2), (8, -1), (12, 0), (6, 1), (-2, 1), (-8, 2)], 2)
        p.line([(-9, -2), (-7, -2), (-4, -1), (2, -1), (8, 0)], 3)
        for x in (-8,-5,-2):
            p.line([(x, -2), (x-1, 1), (x-1, 3)], 1)
        dust(p, phase, -12, 2, 2.2)
    elif profile == "wave":
        swell = 2.0 * sin(phase)
        p.polygon([(-15,-13), (-7,-18), (0,-17), (11+swell,-11), (16+swell,-3), (17+swell,3),
                   (13,12), (7,15), (-2,17), (-13,12), (-10,7), (-5,8), (1,10), (7,7),
                   (9+swell,2), (9+swell,-2), (5,-7), (-1,-10), (-9,-10)], 0)
        p.polygon([(-14,-13), (-7,-16), (0,-15), (10+swell,-10), (14+swell,-3), (15+swell,3),
                   (11,11), (6,14), (-2,16), (-11,12), (-8,9), (-4,10), (1,12), (7,9),
                   (10+swell,4), (11+swell,-2), (7,-8), (1,-12), (-7,-12)], 1)
        p.line([(-12,-14), (-6,-16), (1,-14), (8+swell,-10), (12+swell,-5), (14+swell,2),
                (11,8), (7,11), (0,14), (-7,12)], 2, 3)
        for i in range(4):
            step = phase + i*1.56
            p.cluster(9 + 6*cos(step), 12*sin(step), 3, 3, 2, 224)
        p.line([(-12, -8), (-5,-7), (0,-5)], 2, 2, 140)
        dust(p, phase, -14, 10, 3, 2)
    return p.image


def arc(p, ox, oy, radius, flatten, a0, a1, shade, width=1, alpha=255):
    count = max(3, round((a1 - a0) * radius / 3.4))
    p.line([(ox + radius * cos(a0 + (a1 - a0)*i/count),
             oy + radius * flatten * sin(a0 + (a1 - a0)*i/count)) for i in range(count + 1)], shade, width, alpha)


def grass(p, x, y, height, sway, flower=False):
    p.polygon([(x-4,y), (x-3,y-3), (x-5+sway,y-height+1), (x-1,y-5), (x+sway,y-height),
               (x+1,y-5), (x+4+sway,y-height+2), (x+2,y-3), (x+4,y)], 0, 218)
    p.line([(x-3,y-1),(x-1,y-4),(x-3+sway,y-height+3)], 2, 2, 243)
    p.line([(x,y),(x+1,y-5),(x+sway,y-height+1)], 1, 2, 245)
    p.line([(x+1,y-1),(x+3+sway,y-height+3)], 2, 1, 237)
    if flower:
        p.cluster(x+sway-1, y-height, 3, 3, 2)


def ground(p, radius, squish, phase, key):
    # The centre lies on the preserved ground pivot. Broken exterior daubs and
    # sparser interior marks keep the character readable above the effect.
    broad = key.endswith("_zone")
    profile = key.split("_", 1)[0]
    edge = [radius + (1.0 if i % 3 == 0 else -.9 if i % 4 == 0 else 0) for i in range(36)]
    outline = [(r*cos(i*tau/36), r*squish*sin(i*tau/36)) for i, r in enumerate(edge)]
    p.polygon(outline, 0, 39 if broad else 26)
    p.oval(0, 1, radius*.94, radius*.91*squish, 1, 61 if broad else 43)
    p.oval(-1, -1, radius*.83, radius*.80*squish, 1, 42 if broad else 36)
    for i in range(10):
        a0 = i*tau/10 + (.055 if i%2 else -.03)
        alpha = round(113 + 17*cos(phase + 3*a0))
        arc(p, 0, 0, radius*.98, squish, a0, a0+.45+sin(i*2.1)*.05, 0, 2, alpha)
        if i%3 != 0:
            arc(p, 0, -1, radius*.90, squish, a0+.03, a0+.34, 2, 2, alpha+25)
    for i in range(13 if broad else 9):
        a = i*2.399963 + .05*sin(phase + i)
        r = radius * (.66 + .19*sin(i*4.12))
        x, y = r*cos(a), r*squish*sin(a)
        p.cluster(x, y, 2 if i % 3 else 0, 3 if i%2 else 2, 1, 78 if broad else 61)
    if profile == "grass":
        for i in range(10 if broad else 6):
            a = i*tau/(10 if broad else 6) + .36
            r = radius*(.87+.055*sin(i*3.1))
            grass(p, r*cos(a), r*squish*sin(a), 5 + i%4,
                  sin(phase+i*.8)*1.8, flower=i%3 == 0)
        if broad:
            for i in range(6):
                a = i*2.399963
                p.cluster(radius*.63*cos(a) + sin(phase+i), radius*.63*squish*sin(a), 3, 3, 1, 178)
    elif profile in ("water", "milk"):
        for bend in range(3 if broad else 2):
            a0 = .17 + phase*.08 + bend*2.1
            r = radius*(.32+.18*bend) + 2.0*sin(phase + bend*1.4)
            arc(p, 1-bend, -1+bend, r, squish*.86, a0-.36, a0+1.49, 3, 2, 126-18*bend)
            arc(p, 1-bend, -1+bend, r-2, squish*.86, a0+2.9, a0+4.08, 2, 1, 143-13*bend)
        for i in range(7 if broad else 4):
            a = i*tau/(7 if broad else 4) + .20
            lift = sin(phase+i*.9)
            x, y = (.84+.04*lift)*radius*cos(a), (.85+.04*lift)*radius*squish*sin(a)
            p.cluster(x, y, 3, 3 if i%2 else 4, 2, 189)
            if profile == "milk":
                p.cluster(x-2, y+3, 2, 3, 1, 174)
                p.cluster(x+1.5, y-4.5-lift*2, 3, 2, 2, 191)
            else:
                p.cluster(x+2, y+2, 1, 3, 1, 135)
    elif profile == "feather":
        for i in range(5):
            a = i*tau/5 + phase*.18
            x, y = radius*.82*cos(a), radius*.82*squish*sin(a)
            lean = sin(a) * 4.0
            p.polygon([(x-5,y+3),(x-3,y-3),(x+lean,y-6),(x+4+lean,y-4),
                       (x+3+lean,y),(x-1,y+3)], 1, 216)
            p.polygon([(x-3,y+1),(x-2,y-2),(x+lean,y-5),(x+3+lean,y-4),(x+1+lean,y-1)], 2, 236)
            p.line([(x-4,y+4),(x-1,y),(x+lean+2,y-4)], 3, 1, 240)
    elif profile == "frost":
        for i in range(8):
            a = .22 + i*tau/8
            r = radius*(.85+.07*cos(i*2.3))
            x,y = r*cos(a),r*squish*sin(a)
            height = 6.0 + i%4 + sin(phase+i)*.75
            p.polygon([(x-6,y),(x-4,y-4),(x-1,y-height),(x+2,y-5),(x+4,y-height*.85),(x+6,y-2),(x+3,y+2)],0,235)
            p.polygon([(x-4,y),(x-1,y-height+1),(x+1,y-4),(x+3,y-2),(x+1,y+1)],2,240)
            p.line([(x-2,y-3),(x-1,y-height+2)],3,2,237)
            p.cluster(x+4,y-2,3,2,1,207)
        for i in range(5):
            a = i*2.399963
            x,y = radius*.55*cos(a),radius*.55*squish*sin(a)
            p.cluster(x+cos(phase+i)*2,y+sin(phase+i),3,3,1,175)


def draw_ground(size, pivot, key, frame):
    profile = key.split("_", 1)[0]
    palette = {"grass":"leaf", "water":"water", "milk":"milk", "feather":"white", "frost":"frost"}[profile]
    p = Pixels(size, pivot, palette)
    ground(p, 42.0 if key.endswith("_zone") else 23.0, .58, frame*tau/8, key)
    return p.image


def build():
    OUT.mkdir(exist_ok=True)
    produced = []
    for key, effect in MANIFEST["effects"].items():
        category = effect["category"]
        if category not in {"payload", "aura", "zone"}:
            continue
        w, h = effect["frame_size"]
        pivot = effect["pivot"]
        rows = len(MANIFEST["directions"]) if effect["directional"] else 1
        sheet = Image.new("RGBA", (8*w, rows*h))
        for row in range(rows):
            exposures = set()
            for frame in range(8):
                if category == "payload":
                    tile = draw_payload((w, h), pivot, key, row * tau / rows, frame)
                else:
                    tile = draw_ground((w, h), pivot, key, frame)
                bounds = tile.getchannel("A").getbbox()
                if not bounds or min(bounds[0], bounds[1], w-bounds[2], h-bounds[3]) < 2:
                    raise ValueError(f"Empty or clipped tile: {key} row {row} exposure {frame}: {bounds}")
                exposures.add(tile.tobytes())
                sheet.paste(tile, (frame*w, row*h))
            if len(exposures) != 8:
                raise ValueError(f"Duplicate exposures: {key} row {row}")
        sheet.save(OUT / f"{key}.png")
        produced.append(key)
    print(f"Authored {len(produced)} validated RGBA sheets: " + ", ".join(produced))


if __name__ == "__main__":
    build()

