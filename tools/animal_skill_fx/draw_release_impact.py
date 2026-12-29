"""Native pixel-gouache release, contact, and healing frames for animal combat."""

from collections.abc import Callable
from math import cos, hypot, pi, radians, sin
from pathlib import Path
import hashlib
import json

from PIL import Image, ImageDraw, ImageFont


HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
MANIFEST = PROJECT / "assets/effects/animal_combat/manifest.json"
T = (.06, .22, .39, .54, .67, .80, .91, 1.0)
ALPHA = (226, 249, 251, 225, 184, 137, 91, 53)

# Rendered as unfiltered discrete areas of pigment, darkest ink first.
PALETTES = {
    "oat": ("#645a54", "#a28a72", "#d7bb96", "#f1ddbb"),
    "ivory": ("#655b57", "#a49b84", "#d0c5a6", "#eee1c5"),
    "peach": ("#754e46", "#a37160", "#ca9279", "#e8bc9f"),
    "bronze": ("#6c543d", "#a78052", "#c6a16c", "#e4c894"),
    "earth": ("#5f5144", "#927659", "#b79b73", "#dfc69a"),
    "sand": ("#776249", "#a88960", "#caaa77", "#ebd19e"),
    "fern": ("#495b45", "#70845a", "#9aa676", "#d1cfa0"),
    "olive": ("#535b44", "#777b50", "#a3a16a", "#d9cf9b"),
    "water": ("#436377", "#648b92", "#97bfc1", "#d7e3d7"),
    "frost": ("#526075", "#8399aa", "#b0cbd2", "#e0e9dd"),
    "lilac": ("#605474", "#8b789a", "#b2a1bb", "#e0d4c7"),
    "rose": ("#714b60", "#a1687f", "#c68da0", "#e6b9b3"),
    "slate": ("#50565a", "#7c837f", "#aab1a2", "#e2ddc8"),
    "milk": ("#646c65", "#9ca68f", "#c6c9a9", "#eee5c7"),
}

SHAPES = {
    "wedge": ((-1, .28), (-.73, -.34), (-.33, -.78), (.46, -.63), (1, -.37),
              (.38, .45), (-.24, .78), (-.62, .52)),
    "needle": ((-1, .16), (-.45, -.31), (.22, -.28), (1, 0), (.21, .38), (-.43, .32)),
    "spear": ((-1, .14), (-.64, -.39), (0, -.48), (1, -.05),
              (.42, .37), (-.38, .45), (-.78, .34)),
    "leaf": ((-1, .18), (-.71, -.57), (-.16, -.81), (.5, -.59), (1, -.19),
             (.64, .33), (.17, .67), (-.5, .56)),
    "feather": ((-1, .15), (-.49, -.70), (.0, -.57), (.48, -.69), (1, -.26),
                (.55, -.02), (.7, .18), (.18, .39), (-.47, .47)),
    "drop": ((-1, -.05), (-.43, -.51), (.28, -.74), (.84, -.36), (1, .13),
             (.59, .56), (.11, .70), (-.39, .51)),
    "puff": ((-1, .26), (-.85, -.19), (-.60, -.36), (-.47, -.76), (-.12, -.77),
             (.18, -.59), (.51, -.72), (.76, -.36), (.99, -.08), (.87, .39),
             (.55, .61), (.21, .53), (-.23, .71), (-.63, .50)),
    "diamond": ((-1, .05), (-.18, -.66), (.16, -.53), (1, -.03), (.17, .67), (-.26, .47)),
    "petal": ((-1, .03), (-.56, -.45), (-.02, -.59), (.51, -.83), (1, -.08),
              (.81, .34), (.29, .56), (-.21, .54)),
}


class Paint:
    def __init__(self, dimensions, pivot, palette, index):
        self.image = Image.new("RGBA", dimensions)
        self.pen = ImageDraw.Draw(self.image)
        self.x, self.y = pivot
        self.zoom = dimensions[0] / 48
        self.colors = [tuple(bytes.fromhex(color[1:])) for color in PALETTES[palette]]
        self.index = index
        self.t = T[index]
        self.alpha = ALPHA[index]

    def pigment(self, tone, opacity):
        return (*self.colors[tone], round(self.alpha * opacity))

    def at(self, point):
        x, y = point
        return (round(self.x + self.zoom*x), round(self.y + self.zoom*y))

    def polygon(self, path, tone, a=1):
        self.pen.polygon([self.at(p) for p in path], fill=self.pigment(tone, a))

    def line(self, path, tone, width=1, a=1):
        self.pen.line([self.at(p) for p in path], fill=self.pigment(tone, a),
                      width=max(1, round(width*self.zoom)))

    def point(self, point, tone, size=1, a=1):
        x, y = self.at(point)
        half = round(max(0, size*self.zoom - 1) / 2)
        self.pen.rectangle((x-half,y-half,x+half,y+half), fill=self.pigment(tone, a))

    def dab(self, shape, at, size, tilt=0, a=1):
        """A chipped silhouette with two further uneven pigment deposits."""
        ring = SHAPES[shape]
        dx, dy = at
        rx, ry = size
        mc, ms = cos(tilt), sin(tilt)

        def placed(points, compression, lift):
            return [
                (dx+(x*rx*mc-y*ry*ms)*compression,
                 dy+(x*rx*ms+y*ry*mc)*compression - lift)
                for x, y in points
            ]
        self.polygon(placed(ring, 1, 0), 0, a)
        self.polygon(placed(ring, .88, ry*.08), 1, a)
        self.polygon(placed((ring[0],ring[1],ring[2],ring[3], (.62,-.10),(-.12,.18),(-.60,.09)),
                             .72, ry*.13), 2, a)
        if rx > 2.3 or ry > 2.3:
            self.line(placed(((-.46,-.17),(-.28,-.46),(.03,-.49)), .80, ry*.16), 3, .9, a*.85)

    def brush(self, points, sizes, a=1):
        """A traced band with taper, dark rim, washed body, and broken ivory edge."""
        sides = []
        for i, (x, y) in enumerate(points):
            px, py = points[max(0,i-1)]
            qx, qy = points[min(i+1,len(points)-1)]
            divisor = max(.01,hypot(qx-px,qy-py))
            sides.append((-(qy-py)/divisor,(qx-px)/divisor))

        def edge(offset, factor):
            return [
                (x + (offset+factor)*nx*w, y + (offset+factor)*ny*w)
                for (x,y),(nx,ny),w in zip(points,sides,sizes,strict=True)
            ]
        self.polygon(edge(.00,1) + list(reversed(edge(.00,-1))),0,a)
        self.polygon(edge(-.11,.62) + list(reversed(edge(-.11,-.62))),1,a)
        self.polygon(edge(-.30,.24) + list(reversed(edge(-.30,-.24))),2,a)
        lit = edge(-.40,0)
        for j in range(1,len(lit)-1,3):
            self.line(lit[j:min(j+2,len(lit))],3,.75,a*.84)

    def arc(self, center, radius, start, stop, weight, a=1):
        steps = max(7, round(abs(stop-start)*8))
        angles = [start + (stop-start)*i/(steps-1) for i in range(steps)]
        cx, cy = center
        rx, ry = radius
        points = [(cx+rx*cos(k),cy+ry*sin(k)) for k in angles]
        widths = [max(.36,weight*sin(pi*i/(steps-1))**.42) for i in range(steps)]
        self.brush(points,widths,a)

    def star(self, at, reach, a=1):
        x,y=at
        r=reach
        self.polygon([(x-r,y+.4),(x-.28*r,y-.22*r),(x-.05*r,y-r),(x+.26*r,y-.24*r),
                      (x+.85*r,y-.06),(x+.27*r,y+.24*r),(x,y+.81*r),(x-.23*r,y+.22*r)],1,a)
        self.line(((x-r*.48,y),(x+r*.47,y)),3,1,a)
        self.line(((x,y-r*.5),(x,y+r*.43)),2,1,a)


def scattered(p: Paint, shape, layout, scale=1, lift=0, travel=1):
    """Follow a small hand-placed cloud of pigment chips away from the point."""
    for dx,dy,angle,size in layout:
        drift=(.32+.61*p.t)*travel
        x=dx*drift
        y=dy*drift - lift*(sin(pi*p.t*.78))
        r=size*scale*(1-.55*p.t)
        p.dab(shape,(x,y),(max(.45,r),max(.45,r*.60)),angle+.66*p.t)


LOW_FLECKS = ((-16,4,2.7,2.7),(-9,9,.4,1.4),(16,5,-.2,2.6),(7,11,1.0,1.2))
HIGH_FLECKS = ((-15,-7,-.4,2.2),(-8,-13,2.1,1.7),(3,-17,1.0,2.1),
               (10,-9,-.8,2.5),(16,-2,.35,1.4))


def claw(p):
    lift=-8+8*p.t
    for j in range(3):
        y=lift+j*5
        x=-7+2*j
        p.brush(((x-4,y+7),(x,y+1),(x+6,y-4),(x+12,y-6),(x+17-j*2,y-7)),
                (.4,1.3,2.1,1.5,.32),1-j*.09)
    scattered(p,"needle",((15,-9,-.45,2.4),(16,0,.12,1.9),(11,8,.35,1.2)),.9)


def contact(p):
    stretch=2+5*p.t
    if p.index < 5:
        p.star((-1,0),stretch)
        p.brush(((-3,1),(2,0),(6,-1),(12+p.t*3,-3)),(1.1,2,1.2,.35),.9)
    scattered(p,"needle",((18,-2,0,3.8),(12,9,.5,2.7),(4,-13,1.3,2.2),(-10,-5,-1.9,2.2),(-8,8,2.4,1.8)))


def blunt(p):
    if p.index<5:
        p.dab("puff",(-1,2),(6+3*p.t,4.6+1.2*p.t),-.18,.9)
        p.dab("puff",(3,-3),(4.0+3*p.t,3.4),.15,.9)
        p.star((0,0),3.4,.86)
    scattered(p,"wedge",LOW_FLECKS+((-5,-11,-.6,3.3),(8,-10,.9,2.7)),1.1,2)


def frost_hit(p):
    s=5+6*p.t
    if p.index<6:
        for j in range(6):
            angle=.19+j*pi/3
            p.dab("needle",(cos(angle)*s*.39,sin(angle)*s*.39),(s*.68,1.34),angle)
        p.dab("diamond",(0,0),(3.7,2.7),.3)
    scattered(p,"diamond",((-7,12,1.0,2.8),(13,3,-.6,3.0),(-10,-9,2.1,2.6),(6,-13,1.7,2.2)),1)


def teeth(p, size):
    closing=(.0,.48,.85,1,.87,.75,.66,.59)[p.index]
    jaw=(7.1-4.0*closing)*size
    moving=-3+7*p.t
    for sign in (-1,1):
        y=sign*jaw
        points=((-10*size+moving,y+sign*1.2),(-5*size+moving,y+sign*3.2),
                (moving,y+sign*3.5),(5*size+moving,y+sign*2.4),(10*size+moving,y+sign*.35))
        p.brush(points,(.5,1.3*size,1.4*size,1.08*size,.44))
        for tooth,row in ((-4,2.0),(1,2.6),(6,1.6)):
            if p.index>5 and tooth==1:
                continue
            p.dab("wedge",(moving+tooth*size,y+sign*.58),(row*size,1.25*size),sign*pi*.42)
    if 1<p.index<6:
        p.star((moving+9*size,0),2.5*size)
    scattered(p,"needle",((14,-5,-.3,1.9),(13,6,.29,1.9),(-8,5,2.2,1.4)),size*.8)


def pinch(p, double):
    close=(0,.34,.78,1,.89,.74,.64,.54)[p.index]
    gap=7.5-4.5*close
    for offset in ((-4,4) if double else (0,)):
        for sign in (-1,1):
            x=-7+5*p.t
            y=sign*gap+offset
            path=((x-4,y+sign*.8),(x-1,y+sign*3.2),(x+4,y+sign*3.1), (x+8,y+sign*1.6),(x+10,y-sign*.6))
            p.brush(path,(.55,1.8,2.2,1.5,.38))
            p.dab("wedge",(x+7,y+sign*.6),(2.5,1.25),-sign*.58)
        if 2<=p.index<=5:
            p.star((8,offset),2.4)
    scattered(p,"needle",((15,-6,-.4,2.1),(13,8,.42,1.8)),1)


def thrust(p):
    x=-7+13*p.t
    p.brush(((x-10,3),(x-6,2),(x-1,.5),(x+4,-.5),(x+10,-1)),(.35,.9,2,2.4,.32))
    p.brush(((x-8,-4),(x-3,-4),(x+2,-3),(x+5,-2)),(.36,1.1,1.3,.3),.71)
    p.dab("diamond",(x+1,5),(2.5,.9),-.40,.68)


def throw(p):
    dx=-5+10*p.t
    p.brush(((dx-9,6),(dx-6,2),(dx-3,-1),(dx+2,-4),(dx+8,-6)),
            (.4,1.5,2,1.5,.27))
    p.dab("needle",(dx+8,-9),(2.6,.9),-.35)
    p.dab("wedge",(dx+4,4),(1.7,1.2),1.20,.67)


def magic_release(p):
    dx=-6+11*p.t
    p.arc((dx-1,0),(6.0+2*p.t,6.1),-1.93,1.8,1.7,.87)
    p.dab("diamond",(dx+5,-2),(3.85,2.9),-.37)
    p.dab("petal",(dx+1,5),(3.1,1.7),-.62)
    p.star((dx+10,-7),2.1,.9)


def leaf_release(p):
    x=-6+12*p.t
    p.brush(((x-8,6),(x-5,3),(x,2),(x+4,-3),(x+10,-5)),(.37,1.25,1.65,1.1,.35),.74)
    p.dab("leaf",(x+6,-4),(4.7,2.7),-.45)
    p.dab("leaf",(x-1,3),(3.3,1.9),.27)
    p.line(((x-1,3),(x+.7,3)),3,1,.72)
    p.dab("petal",(x+10,-8),(1.7,.9),-.62,.8)


def water_release(p):
    x=-7+12*p.t
    p.brush(((x-8,5),(x-5,5),(x,3),(x+5,-1),(x+10,-3)),(.33,1.6,2.6,1.8,.41))
    p.dab("drop",(x+8,-5),(3.6,2.05),-.54)
    p.dab("drop",(x+4,5),(2.9,1.26),.18)
    scattered(p,"drop",((13,-10,-.62,2.2),(14,6,.32,1.7)),1)


def frost_release(p):
    x=-5+13*p.t
    p.dab("needle",(x+2,-1),(7.3,2.4),-.21)
    p.dab("diamond",(x-3,-4),(3.2,2.3),-.62)
    p.dab("needle",(x-2,5),(4.2,1.4),.23)
    p.star((x+8,-6),2.2,.86)
    p.dab("wedge",(x-5,1),(1.6,1.2),.4,.6)


def tongue(p):
    extension=(.25,.52,.84,1,.93,.64,.45,.32)[p.index]
    span=4+14*extension
    x=-8+4*p.t
    p.brush(((x,3),(x+span*.24,2),(x+span*.51,.8),(x+span*.75,.4),(x+span,.3)),
            (.66,1.1,1.45,1.65,1.24))
    p.dab("drop",(x+span,0),(2.65,1.83),.10)
    p.point((x+span-1,-.7),3,1,.91)


def sound(p, large=False, hit=False):
    t=p.t
    head=(0 if hit else -5)+8*t
    for j in range(3 if large else 2):
        rx=(5.6 if large else 3.8)+j*2+2.2*t
        ry=(6.3 if large else 4.0)+j*2.1+t*4
        p.arc((head+j*3-5,0),(rx,ry),-1.19,1.19,1.75-j*.29,.98-j*.17)
        if large:
            p.dab("needle",(head+j*3+rx-5,4-j*3),(2.4,1.0),.09,.85)
    scattered(p,"diamond",((14,-11,.3,2.4),(15,9,.48,2.2),(16,-2,1,1.5)),.76)


def feather_fan(p):
    x=-8+11*p.t
    for j in range(4):
        y=(j-1.45)*(3.8+2.8*p.t)
        at=(x+5+sin(j*1.24)*4.1,y)
        angle=(j-1.65)*.40
        p.dab("feather",at,(5.9-j*.46,2.0),angle,.95-j*.08)
        p.line((at,(at[0]+cos(angle)*3,at[1]+sin(angle)*3)),3,.72,.75)
    p.brush(((x-7,4),(x-3,.4),(x,0),(x+4,1)),(.35,1.02,1.58,.41),.81)


def palm(p):
    r=7+4*p.t
    offset=-4+6*p.t
    p.arc((offset-3,1),(r,10.4),-1.48-p.t*.28,1.10,3.2)
    p.arc((offset-1,1),(r+1,12.4),-1.24,.31,.96,.74)
    p.dab("puff",(5+7*p.t,7),(4.6,2.1),.35,.76)
    scattered(p,"needle",((18,3,-.2,2.8),(10,-13,1.1,2.0),(-2,14,-.6,1.8)),.9)


def water_hit(p):
    r=5+8*p.t
    if p.index<6:
        p.brush(((-r,4),(-r*.63,-2),(-r*.23,1),(r*.18,-2),(r*.61,0),(r,5)),
                (.45,2.06,2.86,2.42,1.69,.32),.9)
    scattered(p,"drop",HIGH_FLECKS+LOW_FLECKS,1,3)


def leaf_hit(p):
    if p.index<5:
        p.dab("leaf",(-1,0),(5.8,2.56),.40)
        p.dab("leaf",(2,-1),(4.5,2.24),-.92)
    scattered(p,"leaf",((-17,-3,2.4,4.7),(-7,10,-.3,3.8),(12,-2,-.45,4.5),(5,-14,-.7,3.6),
                        (13,11,.24,3.1),(-5,-15,2.8,2.83)),1.17,2.0)


def wood_hit(p):
    if p.index<5:
        p.dab("wedge",(0,0),(5.4,3.44),-.31)
        p.line(((-3,1),(-1,-1),(4,-2)),3,1,.9)
    scattered(p,"wedge",((*HIGH_FLECKS[0][:3],4.1),(*HIGH_FLECKS[1][:3],3.7),
                         (*HIGH_FLECKS[3][:3],3.5),*LOW_FLECKS),1.45,1.1)


def sand_hit(p, landing=False):
    extent=(.59+.59*p.t)
    rise=1 if landing else 1.45
    for i,(x,y,roll) in enumerate(((-9,4,-.11),(0,0,.13),(8,-2,-.41), (10,4,.03))):
        p.dab("puff",(x*extent*(1.20 if landing else 1),y*rise-2.9*p.t),
              (4.5+3.0*p.t-i*.58,(2.7+1.5*p.t)*rise),roll,1-i*.08)
    scattered(p,"wedge",LOW_FLECKS+((-6,-13,1.1,2.1),(8,-13,.40,1.35)),.64,1.7)


def magic_hit(p):
    r=4+4.0*p.t
    if p.index<6:
        for j in range(4):
            angle=.51+j*pi/2
            p.dab("petal",(cos(angle)*r,sin(angle)*r),(4.5,2.18),angle,.91)
        p.star((0,-.5),3.3)
    scattered(p,"diamond",HIGH_FLECKS[::2]+LOW_FLECKS,.86,1.3)


def feather_hit(p):
    if p.index<4:
        p.dab("feather",(-1,-1),(5,2.44),-.62)
    scattered(p,"feather",((-17,-3,2.9,4.9),(-7,9,1.53,3.75),(14,1,.55,4.7),(10,-12,-.9,4.05),
                           (-8,-13,2.05,3.52),(9,12,.64,2.43)),1.13,2)


def shield_break(p):
    if p.index<4:
        r=5+2.8*p.t
        p.arc((-.8,0),(r,9),-.94,1.17,1.72,.92)
        p.arc((-.9,0),(r,9),2.15,4.05,1.72,.92)
        p.line(((1,-5),(-1,-2),(1,1),(-2,4)),3,1,.94)
    scattered(p,"wedge",((-17,0,3,5),(-9,-11,.56,4.1),(4,-12,1.45,4.22),(15,-3,-.52,4.8),
                         (9,9,.55,3.63),(-9,11,1.07,3.47),(4,10,.88,2.7)),1.38)


def wave(p, ocean=False):
    rx=7+13*p.t
    ry=3+6.8*p.t
    weight=1.45 if ocean else .97
    for j,start in enumerate((.02,.42*pi,.85*pi,1.41*pi)):
        p.arc((0,1),(rx,ry),start,start+(.86 if ocean else .71),weight*(1+j*.08),.86)
    if ocean:
        for side in (-1,1):
            p.brush(((side*(rx-4),2),(side*(rx-2),-2),(side*(rx-1),-5),(side*(rx-3),-7.4)),
                    (.35,1.27,1.56,.4),.87)
        scattered(p,"drop",HIGH_FLECKS+LOW_FLECKS,.94,2.8)
    else:
        for side in (-1,1):
            p.dab("puff",(side*(rx-3),3),(3.2+2*p.t,2.4),.13*side,.76)
        scattered(p,"wedge",LOW_FLECKS+((-8,-8,1.2,2.1),(9,-7,.9,2.6)),.91,1.2)


def speed(p):
    start=-14+5*p.t
    for j,(y,span) in enumerate(((-8,9),(-4,13),(0,16),(4,10),(7,8))):
        s=start+(j%2)*2.2
        length=span*(.67+.49*p.t)
        p.brush(((s,y+1.6),(s+length*.28,y+1),(s+length*.67,y+.32),(s+length,y)),
                (.33,1.1,1.44,.26),.94-j*.085)
    p.dab("needle",(6+p.t*4,-5),(2.7,1),-.14,.67)


def thorn(p):
    origin=-6+6*p.t
    for j in range(4):
        angle=(j-1.64)*.47
        x=origin+cos(angle)*(2.5+6.5*p.t)
        y=sin(angle)*(5.4+5.4*p.t)
        p.dab("spear",(x,y),(4.1+2.5*p.t,1.97),angle,.92-j*.04)
        if j in (1,2):
            p.dab("leaf",(x-2.2,y+2.4),(2.9,1.6),angle+.71,.83)


def healing(p, kind):
    t=p.t
    if kind != "cast":
        r=7+7.3*t
        y=4+1.4*t
        if kind in ("water","milk"):
            weight=2.03 if kind=="milk" else 1.43
            p.arc((0,y),(r,r*.40),.12,1.34,weight,.79)
            p.arc((0,y),(r,r*.40),1.74,2.81,weight,.82)
            p.arc((0,y),(r,r*.40),3.28,5.57,weight*.75,.65)
            if kind=="milk":
                p.dab("drop",(0,y+5),(5.4,1.66),.14,.68)
        else:
            for center in (-1.05,.24,1.54,2.67,3.82):
                x=cos(center)*r
                dy=sin(center)*r*.44+y
                p.dab("leaf",(x,dy),(3.5,1.75),center+1.46,.88)
    for i,(x,y) in enumerate(((-10,0),(8,3),(-2,-6),(4,1))):
        at=(x*(.75+.25*t),y-10.9*t-i*.6)
        if kind=="grass":
            p.dab("leaf",at,(3.6-i*.26,1.76),-.70+i*.48)
        elif kind in ("water","milk"):
            p.dab("drop",at,(3.42-i*.27,1.78),-.96+i*.56)
        else:
            p.dab("petal",at,(2.98-i*.24,1.65),-.68+i*.4)
        if i in (0,3):
            p.point((at[0]+2.4,at[1]-1.4),3,1,.88)
    if kind in ("ring","cast") and p.index<7:
        p.star((0,-1-8*t),2.85,.87)
        if kind=="ring":
            p.star((-12,3-6*t),1.95,.71)


PAINTERS: dict[str, tuple[str, Callable[[Paint], None]]] = {
    "claw_swipe": ("oat", claw),
    "hit_spark": ("bronze", contact),
    "blunt_hit": ("earth", blunt),
    "frost_hit": ("frost", frost_hit),
    "heal_ring": ("olive", lambda p: healing(p,"ring")),
    "bite": ("ivory", lambda p: teeth(p,1.00)),
    "small_bite": ("ivory", lambda p: teeth(p,.76)),
    "wide_bite": ("oat", lambda p: teeth(p,1.26)),
    "pincer": ("peach", lambda p: pinch(p,False)),
    "double_pincer": ("peach", lambda p: pinch(p,True)),
    "short_thrust": ("oat", thrust),
    "throw_release": ("earth", throw),
    "magic_release": ("lilac", magic_release),
    "leaf_release": ("fern", leaf_release),
    "water_release": ("water", water_release),
    "frost_release": ("frost", frost_release),
    "tongue_release": ("rose", tongue),
    "voice_release": ("bronze", sound),
    "roar": ("bronze", lambda p: sound(p,large=True)),
    "feather_fan": ("peach", feather_fan),
    "palm_sweep": ("earth", palm),
    "water_hit": ("water", water_hit),
    "leaf_hit": ("olive", leaf_hit),
    "wood_hit": ("earth", wood_hit),
    "sand_hit": ("sand", sand_hit),
    "magic_hit": ("lilac", magic_hit),
    "voice_hit": ("water", lambda p: sound(p,hit=True)),
    "feather_hit": ("slate", feather_hit),
    "shield_break": ("frost", shield_break),
    "landing_dust": ("earth", lambda p: sand_hit(p,landing=True)),
    "ground_wave": ("bronze", wave),
    "tide_burst": ("water", lambda p: wave(p,ocean=True)),
    "speed_lines": ("ivory", speed),
    "thorn_retort": ("olive", thorn),
    "heal_cast": ("fern", lambda p: healing(p,"cast")),
    "grass_heal": ("fern", lambda p: healing(p,"grass")),
    "water_heal": ("water", lambda p: healing(p,"water")),
    "milk_heal": ("milk", lambda p: healing(p,"milk")),
}


def render_atlas(row, key, direction_count):
    shape = tuple(row["frame_size"])
    pivot = tuple(row["pivot"])
    palette, painter = PAINTERS[key]
    painted = []
    for index in range(8):
        frame = Paint(shape,pivot,palette,index)
        painter(frame)
        painted.append(frame.image)
    image = Image.new("RGBA",(shape[0]*8,shape[1]*direction_count))
    coverage = []
    for heading in range(direction_count):
        for i, frame in enumerate(painted):
            cell = frame.rotate(-heading*45,Image.Resampling.NEAREST,center=pivot) if heading else frame
            rect = cell.getchannel("A").getbbox()
            if not rect or min(rect[0],rect[1],shape[0]-rect[2],shape[1]-rect[3]) < 1:
                raise ValueError(f"{key}, direction {heading}, frame {i+1}: clipped or empty {rect}")
            image.paste(cell,(i*shape[0],heading*shape[1]))
            coverage.append(rect)
    if len({frame.tobytes() for frame in painted})!=8:
        raise ValueError(f"{key} has a repeated canonical drawing")
    combined = [min(box[0] for box in coverage),min(box[1] for box in coverage),
                max(box[2] for box in coverage),max(box[3] for box in coverage)]
    return image, painted[2], combined


def main():
    manifest=json.loads(MANIFEST.read_text(encoding="utf-8"))
    effects={key:row for key,row in manifest["effects"].items() if row["category"] in ("release","impact")}
    assert set(effects)==set(PAINTERS),set(effects)^set(PAINTERS)
    target=HERE/"staged"
    target.mkdir(parents=True,exist_ok=True)
    report={}
    cols,w,h=5,188,118
    contact=Image.new("RGBA",(cols*w,((len(effects)+cols-1)//cols)*h),"#394436")
    labels=ImageDraw.Draw(contact)
    font=ImageFont.truetype("C:/Windows/Fonts/consola.ttf", 15)
    for number,(key,row) in enumerate(effects.items()):
        directions=len(manifest["directions"]) if row["directional"] else 1
        atlas,exposure,bounds=render_atlas(row,key,directions)
        filename=target/f"{key}.png"
        atlas.save(filename,optimize=True)
        with Image.open(filename) as check:
            assert check.mode=="RGBA" and check.size==atlas.size and check.tobytes()==atlas.tobytes()
        report[key]={"category":row["category"],"frame_size":row["frame_size"],"pivot":row["pivot"],
                     "frames":8,"rows":directions,"bounds":bounds,
                     "sha256":hashlib.sha256(filename.read_bytes()).hexdigest()}
        x,y=(number%cols)*w,(number//cols)*h
        labels.rectangle((x+2,y+2,x+w-3,y+h-3),fill="#ece6d6")
        labels.text((x+12,y+8),key,font=font,fill="#3a3f31")
        rect=exposure.getbbox()
        trimmed=exposure.crop(rect)
        if trimmed.width*2<=w-16 and trimmed.height*2<=h-35:
            trimmed=trimmed.resize((trimmed.width*2,trimmed.height*2),Image.Resampling.NEAREST)
        contact.alpha_composite(trimmed,(x+(w-trimmed.width)//2,y+29+(h-35-trimmed.height)//2))
    contact.convert("RGB").save(HERE/"release_impact_peak_contact.png")
    (HERE/"release_impact_art_manifest.json").write_text(json.dumps({
        "source":"native pixel pigment surfaces",
        "directions":manifest["directions"],
        "effects":report,
    },indent=2)+"\n",encoding="utf-8")
    print(f"PASS {len(effects)} staged RGBA action sheets and all cells inside pivots.")


if __name__ == "__main__":
    main()
