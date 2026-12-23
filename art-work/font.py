"""
Slock's own typeface, drawn from scratch in the logo's shapes (models.py): squared, wide and heavy, with big round
outer corners and tight inner ones, leaning forward as if it's moving. Capitals, figures and punctuation; small letters
come out as capitals.

    python3 art-work/font.py        writes fonts/slock.ttf, and fonts/slock_edge.ttf: the same letters swollen by
                                    EDGE all round, to go behind them as an outline (needs fontTools)

Each glyph is a list of outlines, and each outline a list of corners (x, y, radius), one unit to a capital's height.
"""
import math
import os

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "fonts")

CAP = 700                        # font units to a capital's height (1000 to the em)
SLANT = 0.17                     # how far the top leans forward, per unit of height
GAP = 0.085                      # space between letters
EDGE = 0.075                     # how much bigger the outline's letters are, all round

S = 0.25                         # stems ...
B = 0.21                         # ... and bars
W = 0.84                         # the usual width
R = 0.22                         # outer corners ...
I = 0.06                         # ... inner ones ...
E = 0.025                        # ... and the ends of strokes
M0, M1 = 0.5 - B / 2, 0.5 + B / 2  # the middle bar


def box(x0, y0, x1, y1, r=I):
    return [(x0, y0, r), (x1, y0, r), (x1, y1, r), (x0, y1, r)]


def turned(outline, w):
    """Half a turn round the middle of a glyph `w` wide."""
    return [(w - x, 1 - y, r) for x, y, r in outline]


def glyphs():
    w, s, b, h = W, S, B, W / 2
    g = {}
    g["A"] = w, [[(0, 0, E), (s, 0, E), (s, .25, I), (w - s, .25, I), (w - s, 0, E), (w, 0, E), (w, 1, R), (0, 1, R)],
                 box(s, .25 + b, w - s, 1 - b)]
    g["B"] = w, [[(0, 0, E), (w, 0, R), (w, .46, .05), (w - .05, .5, 0), (w, .54, .05), (w, 1, R), (0, 1, E)],
                 box(s, b, w - s, M0), box(s, M1, w - s, 1 - b)]
    g["C"] = w - .02, [[(0, 0, R), (w - .02, 0, E), (w - .02, b, E), (s, b, I), (s, 1 - b, I), (w - .02, 1 - b, E),
                        (w - .02, 1, E), (0, 1, R)]]
    g["D"] = w, [[(0, 0, E), (w, 0, R), (w, 1, R), (0, 1, E)], box(s, b, w - s, 1 - b)]
    g["E"] = .76, [[(0, 0, E), (.76, 0, E), (.76, b, E), (s, b, I), (s, M0, I), (.68, M0, E), (.68, M1, E), (s, M1, I),
                    (s, 1 - b, I), (.76, 1 - b, E), (.76, 1, E), (0, 1, E)]]
    g["F"] = .74, [[(0, 0, E), (s, 0, E), (s, .34, I), (.66, .34, E), (.66, .34 + b, E), (s, .34 + b, I), (s, 1 - b, I),
                    (.74, 1 - b, E), (.74, 1, E), (0, 1, E)]]
    g["G"] = w, [[(0, 0, R), (w, 0, E), (w, .58, E), (w * .5, .58, E), (w * .5, .4, E), (w - s, .4, I), (w - s, b, I),
                  (s, b, I), (s, 1 - b, I), (w, 1 - b, E), (w, 1, E), (0, 1, R)]]
    g["H"] = w, [[(0, 0, E), (s, 0, E), (s, M0, I), (w - s, M0, I), (w - s, 0, E), (w, 0, E), (w, 1, E), (w - s, 1, E),
                  (w - s, M1, I), (s, M1, I), (s, 1, E), (0, 1, E)]]
    g["I"] = s, [box(0, 0, s, 1, E)]
    g["J"] = .74, [[(0, 0, R), (.74, 0, R), (.74, 1, E), (.74 - s, 1, E), (.74 - s, b, I), (s, b, I), (s, .36, E),
                    (0, .36, E)]]
    g["K"] = w, [[(0, 0, E), (s, 0, E), (s, .31, I), (w - .32, 0, E), (w, 0, E), (s + .24, .5, .03), (w, 1, E),
                  (w - .32, 1, E), (s, .69, I), (s, 1, E), (0, 1, E)]]
    g["L"] = .72, [[(0, 0, E), (.72, 0, E), (.72, b, E), (s, b, I), (s, 1, E), (0, 1, E)]]
    m = 1.06
    g["M"] = m, [[(0, 0, E), (s, 0, E), (s, .52, .02), (m / 2 - .06, .2, .02), (m / 2 + .06, .2, .02), (m - s, .52, .02),
                  (m - s, 0, E), (m, 0, E), (m, 1, E), (m - s, 1, E), (m / 2, .56, .02), (s, 1, E), (0, 1, E)]]
    g["N"] = w + .02, [[(0, 0, E), (s, 0, E), (s, .55, .02), (w + .02 - s, 0, E), (w + .02, 0, E), (w + .02, 1, E),
                        (w + .02 - s, 1, E), (w + .02 - s, .45, .02), (s, 1, E), (0, 1, E)]]
    g["O"] = w, [box(0, 0, w, 1, R), box(s, b, w - s, 1 - b)]
    g["P"] = w, [[(0, 0, E), (s, 0, E), (s, .29, I), (w, .29, R), (w, 1, R), (0, 1, E)], box(s, .29 + b, w - s, 1 - b)]
    g["Q"] = w, [[(0, 0, R), (.42, 0, .02), (.42, -.14, E), (.7, -.14, E), (.7, 0, .02), (w, .06, .14), (w, 1, R),
                  (0, 1, R)], box(s, b, w - s, 1 - b)]
    g["R"] = w, [[(0, 0, E), (s, 0, E), (s, .29, .03), (.43, .29, .02), (.57, 0, E), (w, 0, E), (.66, .3, .02),
                  (w, .36, .14), (w, 1, R), (0, 1, E)], box(s, .29 + b, w - s, 1 - b)]
    g["S"] = w, [[(0, 0, E), (w, 0, R), (w, M1, R), (s, M1, I), (s, 1 - b, I), (w, 1 - b, E), (w, 1, E), (0, 1, R),
                  (0, M0, R), (w - s, M0, I), (w - s, b, I), (0, b, E)]]
    t = .8
    g["T"] = t, [[(t / 2 - s / 2, 0, E), (t / 2 + s / 2, 0, E), (t / 2 + s / 2, 1 - b, I), (t, 1 - b, E), (t, 1, E),
                  (0, 1, E), (0, 1 - b, E), (t / 2 - s / 2, 1 - b, I)]]
    g["U"] = w, [[(0, 0, R), (w, 0, R), (w, 1, E), (w - s, 1, E), (w - s, b, I), (s, b, I), (s, 1, E), (0, 1, E)]]
    g["V"] = w, [[(h - .17, 0, E), (h + .17, 0, E), (w, 1, E), (w - .27, 1, E), (h, .32, .02), (.27, 1, E), (0, 1, E)]]
    g["W"] = 1.24, [[(.15, 0, E), (.47, 0, E), (.62, .44, .02), (.77, 0, E), (1.09, 0, E), (1.24, 1, E), (.99, 1, E),
                     (.9, .4, .02), (.73, .88, E), (.51, .88, E), (.34, .4, .02), (.25, 1, E), (0, 1, E)]]
    g["X"] = w, [[(0, 0, E), (.3, 0, E), (h, .3, .02), (w - .3, 0, E), (w, 0, E), (h + .15, .5, .02), (w, 1, E),
                  (w - .3, 1, E), (h, .7, .02), (.3, 1, E), (0, 1, E), (h - .15, .5, .02)]]
    g["Y"] = w, [[(h - s / 2, 0, E), (h + s / 2, 0, E), (h + s / 2, .38, .02), (w, 1, E), (w - .29, 1, E), (h, .6, .02),
                  (.29, 1, E), (0, 1, E), (h - s / 2, .38, .02)]]
    g["Z"] = .8, [[(0, 0, E), (.8, 0, E), (.8, b, E), (.37, b, .02), (.8, .74, E), (.8, 1, E), (0, 1, E), (0, 1 - b, E),
                   (.43, 1 - b, .02), (0, .26, E)]]
    n = .78                                       # the figures are all one width, so a counting number doesn't jitter
    g["0"] = n, [box(0, 0, n, 1, R), box(s, b, n - s, 1 - b)]
    g["1"] = n, [[(.29, 0, E), (.29 + s, 0, E), (.29 + s, 1, E), (.3, 1, E), (.08, .84, E), (.08, .6, E), (.29, .72, .02)]]
    g["2"] = n, [[(0, 0, E), (n, 0, E), (n, b, E), (s, b, I), (s, M0, I), (n, M0, R), (n, 1, R), (0, 1, E),
                  (0, 1 - b, E), (n - s, 1 - b, I), (n - s, M1, I), (0, M1, R)]]
    g["3"] = n, [[(0, 0, E), (n, 0, R), (n, .46, .05), (n - .05, .5, 0), (n, .54, .05), (n, 1, R), (0, 1, E),
                  (0, 1 - b, E), (n - s, 1 - b, I), (n - s, M1, I), (.17, M1, E), (.17, M0, E), (n - s, M0, I),
                  (n - s, b, I), (0, b, E)]]
    g["4"] = n, [[(.43, 0, E), (.43 + s, 0, E), (.43 + s, .19, .02), (n, .19, E), (n, .39, E), (.43 + s, .39, .02),
                  (.43 + s, 1, E), (.33, 1, E), (0, .42, E), (0, .19, E), (.43, .19, .02)],
                 [(.24, .39, .01), (.43, .39, .01), (.43, .74, .01)]]
    g["5"] = n, [[(0, 0, E), (n, 0, R), (n, M1, R), (s, M1, I), (s, 1 - b, I), (n, 1 - b, E), (n, 1, E), (0, 1, E),
                  (0, M0, E), (n - s, M0, I), (n - s, b, I), (0, b, E)]]
    six = [[(0, 0, R), (n, 0, R), (n, M1, R), (s, M1, I), (s, 1 - b, I), (n - .03, 1 - b, E), (n - .03, 1, E),
            (0, 1, R)], box(s, b, n - s, M0)]
    g["6"] = n, six
    g["7"] = n, [[(.16, 0, E), (.45, 0, E), (n, .7, .04), (n, 1, E), (0, 1, E), (0, 1 - b, E), (n - .28, 1 - b, .02)]]
    g["8"] = n, [[(0, 0, R), (n, 0, R), (n, .46, .05), (n - .04, .5, 0), (n, .54, .05), (n, 1, R), (0, 1, R),
                  (0, .54, .05), (.04, .5, 0), (0, .46, .05)], box(s, b, n - s, M0), box(s, M1, n - s, 1 - b)]
    g["9"] = n, [turned(o, n) for o in six]
    p, a = .62, .1
    g["+"] = p, [[(p / 2 - a, .19, E), (p / 2 + a, .19, E), (p / 2 + a, .5 - a, 0), (p, .5 - a, E), (p, .5 + a, E),
                  (p / 2 + a, .5 + a, 0), (p / 2 + a, .81, E), (p / 2 - a, .81, E), (p / 2 - a, .5 + a, 0),
                  (0, .5 + a, E), (0, .5 - a, E), (p / 2 - a, .5 - a, 0)]]
    g["-"] = .5, [box(0, .4, .5, .6, E)]
    x = .56                                       # a small times sign, for "x3"
    g["\u00d7"] = x, [[(0, .06, E), (.2, .06, E), (x / 2, .19, 0), (x - .2, .06, E), (x, .06, E), (x / 2 + .11, .32, 0),
                       (x, .58, E), (x - .2, .58, E), (x / 2, .45, 0), (.2, .58, E), (0, .58, E),
                       (x / 2 - .11, .32, 0)]]
    g["!"] = .27, [[(.03, .39, E), (.24, .39, E), (.27, 1, E), (0, 1, E)], box(.02, 0, .25, .22, .04)]
    g["?"] = .74, [[(.24, .385, E), (.24 + s, .385, E), (.24 + s, .42, .01), (.74, .42, R), (.74, 1, R), (0, 1, E),
                    (0, 1 - b, E), (.74 - s, 1 - b, I), (.74 - s, .42 + b, I), (.24, .42 + b, .1)],
                   box(.25, 0, .48, .22, .04)]
    g["."] = .23, [box(0, 0, .23, .22, .04)]
    g[","] = .23, [[(0, -.14, E), (.14, -.14, E), (.23, .06, E), (.23, .22, .04), (0, .22, .04)]]
    g[":"] = .23, [box(0, .12, .23, .34, .04), box(0, .62, .23, .84, .04)]
    g["\u00b7"] = .23, [box(0, .39, .23, .61, .04)]
    g["'"] = .2, [[(.04, .66, E), (.17, .66, E), (.2, 1, E), (0, 1, E)]]
    g["/"] = .6, [[(0, -.06, E), (.23, -.06, E), (.6, 1.06, E), (.37, 1.06, E)]]
    g["\u2014"] = .9, [box(0, .4, .9, .6, E)]
    return g


def area(corners):
    return sum(x0 * y1 - x1 * y0 for (x0, y0, _), (x1, y1, _) in zip(corners, corners[1:] + corners[:1])) / 2


def swell(corners, d):
    """An outline with every side moved out by `d` (in, if d < 0: a hole closing up). None if that closes it."""
    way = 1 if area(corners) > 0 else -1
    # The nicks in B, 3 and 8 are narrower than the outline: they go.
    nicks = {i for i, (x, y, r) in enumerate(corners) if r == 0 and all(
        abs(x - corners[j % len(corners)][0]) + abs(y - corners[j % len(corners)][1]) < .12 for j in (i - 1, i + 1))}
    gone = {j % len(corners) for i in nicks for j in (i - 1, i, i + 1)}
    corners = [c for i, c in enumerate(corners) if i not in gone]
    out = []
    for i, (x, y, r) in enumerate(corners):
        (ax, ay, _), (bx, by, _) = corners[i - 1], corners[(i + 1) % len(corners)]
        la, lb = math.hypot(x - ax, y - ay), math.hypot(bx - x, by - y)
        ux, uy, vx, vy = (x - ax) / la, (y - ay) / la, (bx - x) / lb, (by - y) / lb
        turn = (ux * vy - uy * vx) * way          # above 0 at an outward corner
        reach = d * way / max(0.35, 1 + ux * vx + uy * vy)   # (sharp tips are cut short)
        out.append((x + (uy + vy) * reach, y - (ux + vx) * reach, max(0, r + d) if turn > 0 else max(0, r - d)))
    if area(out) * way <= 0 or (d < 0 and min(max(c[k] for c in out) - min(c[k] for c in out) for k in (0, 1)) < .03):
        return None
    return out


def draw(outlines, edge=0.0):
    pen = TTGlyphPen(None)
    for k, corners in enumerate(outlines):
        hole = k > 0 and all(min(c[0] for c in outlines[0]) <= x <= max(c[0] for c in outlines[0]) and
                             min(c[1] for c in outlines[0]) <= y <= max(c[1] for c in outlines[0]) for x, y, _ in corners)
        if edge:
            corners = swell(corners, -edge if hole else edge)
            if corners is None:
                continue
        if (area(corners) > 0) != hole:                    # solid shapes run clockwise, holes the other way
            corners = corners[::-1]

        def at(x, y):
            return round((x + y * SLANT) * CAP), round(y * CAP)
        first = True
        for i, (x, y, r) in enumerate(corners):
            (ax, ay, _), (bx, by, _) = corners[i - 1], corners[(i + 1) % len(corners)]
            da, db = ((ax - x) ** 2 + (ay - y) ** 2) ** .5, ((bx - x) ** 2 + (by - y) ** 2) ** .5
            r = min(r, da * .5, db * .5)
            start = at(x + (ax - x) * r / da, y + (ay - y) * r / da)
            (pen.moveTo if first else pen.lineTo)(start)
            first = False
            if r > 0:                             # one curve pulled right into the corner: squarer than a circle
                q = .3
                p1 = x + (ax - x) * r * q / da, y + (ay - y) * r * q / da
                p2 = x + (bx - x) * r * q / db, y + (by - y) * r * q / db
                pen.qCurveTo(at(*p1), at(*p2), at(x + (bx - x) * r / db, y + (by - y) * r / db))
        pen.closePath()
    return pen.glyph()


def write(name, edge):
    names, cmap, shapes, widths = [".notdef", "space"], {32: "space", 160: "space"}, {}, {}
    shapes[".notdef"] = draw([box(0, 0, .5, 1, E)])
    shapes["space"] = TTGlyphPen(None).glyph()
    widths[".notdef"], widths["space"] = (round(.6 * CAP), 0), (round(.4 * CAP), 0)
    for ch, (w, outlines) in glyphs().items():
        glyph = f"u{ord(ch):04X}"
        names.append(glyph)
        cmap[ord(ch)] = glyph
        if ch.isalpha():
            cmap[ord(ch.lower())] = glyph
        shapes[glyph] = draw([[(x + GAP / 2, y, r) for x, y, r in o] for o in outlines], edge)
        widths[glyph] = round((w + GAP) * CAP), 0
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(shapes)
    fb.setupHorizontalMetrics({n: (widths[n][0], getattr(shapes[n], "xMin", 0) or 0) for n in names})
    fb.setupHorizontalHeader(ascent=860, descent=-190)
    fb.setupNameTable({"familyName": name, "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=860, sTypoDescender=-190, usWinAscent=860, usWinDescent=190, sCapHeight=CAP)
    fb.setupPost()
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name.lower().replace(" ", "_") + ".ttf")
    fb.save(path)
    print("font", path, len(names), "glyphs")


write("Slock", 0.0)
write("Slock Edge", EDGE)
