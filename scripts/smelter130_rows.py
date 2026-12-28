#!/usr/bin/env python3
"""1.3 (smelter_frame; the designer: "Smelter building art looks a bit weird, it needs a wooden frame
around the front or something maybe a few mockups"): the smelter's options A, B, and C were drawn
here; the designer picked C, the bloomery (TileArt.STRUCTURES.smelter), and only it is spliced now
(option_a and option_b are kept for reference). Drawn pixel by pixel in the smelter's own stone and slate and the armoury door's timber,
and spliced into game/view/tile_art.gd's DRAWN between its smelter_frame markers. Run it again after
changing a drawing here:

    python3 scripts/smelter130_rows.py            # rewrites the rows in game/view/tile_art.gd

The fire (forge_fire / forge_ash), the charcoal heap, and the iron bars are the map's own
pictures, laid over these by STRUCTURES.smelter."""
import sys

PAL = {
    # slate roof (STRUCTURES.smelter's)
    "a": "48525c", "c": "66717c", "d": "6e7a86", "g": "8d98a3", "h": "7d8893",
    # pale stone of the stack
    "b": "dbdbdb", "e": "cccccc", "f": "c2c2c2",
    # wall stone, dark to light, and the ground ledge
    "i": "a3a39c", "j": "96968f", "w": "7f7f78", "x": "62625d", "v": "b8b8b1", "n": "5a5450",
    # the furnace mouth
    "l": "2a2624", "r": "4a2a1e",
    # timber (the armoury door's)
    "K": "3a3430", "D": "5e4630", "M": "7a5a3c", "L": "a87e54", "S": "6a4e34", "P": "c8a480",
    # iron
    "I": "4a4e52", "Y": "8a9096",
    # the bloomery's stack: the wall stone a hair cooler (green over red), so the winter's snow, which
    # settles on warm greys, leaves the hot stack bare
    "o": "a1a3a3", "p": "949797", "s": "b6b8b8", "t": "7d7f7f", "u": "606262",
}


class C:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.g = [["."] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = c

    def rect(self, x0, y0, x1, y1, c):   # inclusive
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)

    def hline(self, x0, x1, y, c):
        self.rect(x0, y, x1, y, c)

    def vline(self, x, y0, y1, c):
        self.rect(x, y0, x, y1, c)

    def rows(self):
        return ["".join(r) for r in self.g]


def slate_roof(cv, y0, y1, x0=0, x1=31):
    """The smelter's flat slate roof seen from above, its eave the last two rows."""
    cv.rect(x0, y0, x1, y1, "d")
    cv.hline(x0 + 1, x1 - 1, y0, "a")
    cv.vline(x0, y0 + 1, y1, "a")
    cv.vline(x1, y0 + 1, y1, "a")
    cv.vline(x0 + 1, y0 + 1, y1 - 3, "c")
    cv.vline(x0 + 2, y0 + 1, y1 - 3, "c")
    cv.vline(x1 - 1, y0 + 1, y1 - 3, "c")
    cv.vline(x1 - 2, y0 + 1, y1 - 3, "c")
    cv.hline(x0 + 1, x1 - 1, y1 - 2, "g")
    cv.hline(x0 + 1, x1 - 1, y1 - 1, "h")
    cv.hline(x0 + 1, x1 - 1, y1, "h")


def stone_wall(cv, y0, y1, x0=0, x1=31, seed=0):
    """Coursed stone: light with darker stones scattered by course."""
    cv.rect(x0, y0, x1, y1, "i")
    for row, y in enumerate(range(y0 + 2, y1, 3)):
        off = (row * 5 + seed) % 7
        for x in range(x0 + off, x1, 8):
            cv.hline(x, min(x + 2, x1), y, "j")


def ground_ledge(cv, y0, x0=0, x1=31):
    cv.hline(x0, x1, y0, "v")
    cv.rect(x0, y0 + 1, x1, y0 + 3, "w")
    cv.hline(x0, x1, y0 + 4, "x")


def post(cv, x, y0, y1, right=False):
    """A squared timber post, lit from the left: outline, light face, dark side."""
    if right:
        cv.vline(x, y0, y1, "L")
        cv.vline(x + 1, y0, y1, "D")
        cv.vline(x + 2, y0, y1, "K")
    else:
        cv.vline(x, y0, y1, "K")
        cv.vline(x + 1, y0, y1, "L")
        cv.vline(x + 2, y0, y1, "D")


def beam(cv, x0, x1, y, pegs=()):
    """A heavy timber beam three rows deep, its underside in shadow; pegs where posts meet it."""
    cv.hline(x0, x1, y, "L")
    cv.hline(x0, x1, y + 1, "M")
    cv.hline(x0, x1, y + 2, "D")
    cv.hline(x0, x1, y + 3, "K")
    for px in pegs:
        cv.set(px, y + 1, "K")


def brace(cv, x, y, dx, n):
    """A knee brace: a diagonal of timber from a post up to the beam."""
    for k in range(n):
        cv.set(x + dx * k, y - k, "M")
        cv.set(x + dx * k, y - k + 1, "D")


def mouth(cv, x0, x1, y0, y1):
    """The furnace mouth: a dark recess under a stone arch, a hearth stone at its foot."""
    cv.rect(x0, y0 + 1, x1, y1, "l")
    cv.hline(x0 + 2, x1 - 2, y0, "l")
    # the arch's stones
    cv.hline(x0 + 2, x1 - 2, y0 - 1, "x")
    cv.set(x0 + 1, y0, "x")
    cv.set(x1 - 1, y0, "x")
    cv.vline(x0 - 1, y0 + 1, y1, "x")
    cv.vline(x1 + 1, y0 + 1, y1, "x")
    cv.set(x0, y0, "x")
    cv.set(x1, y0, "x")
    # a warm glow left on the back of the recess, under where the fire is drawn
    cv.hline(x0 + 1, x1 - 1, y0 + 2, "r")
    cv.hline(x0 + 1, x1 + 1, y1 + 1, "v")


def stack(cv, cx, top, x_half=3):
    """The squat pale-stone stack on the roof (STRUCTURES.smelter's)."""
    x0, x1 = cx - x_half, cx + x_half - 1
    cv.rect(x0, top, x1, top + 5, "e")
    cv.hline(x0, x1, top, "b")
    cv.vline(x0, top + 1, top + 5, "f")
    cv.rect(x0 + 1, top + 2, x0 + 2, top + 3, "f")


def option_a():
    """A: the smelter as it is, framed in timber: corner posts with knee braces, a heavy eave beam
    across the front, and a timber lintel and jambs round an arched furnace mouth."""
    cv = C(32, 32)
    slate_roof(cv, 0, 12)
    stack(cv, 25, 0)
    stone_wall(cv, 16, 26)
    ground_ledge(cv, 27)
    beam(cv, 0, 31, 13, pegs=(1, 30))
    post(cv, 0, 16, 28)
    post(cv, 29, 16, 28, right=True)
    brace(cv, 3, 18, 1, 3)
    brace(cv, 28, 18, -1, 3)
    mouth(cv, 11, 21, 19, 26)
    # the furnace's timber frame: a lintel over the arch, jambs down its sides
    cv.hline(8, 24, 16, "L")
    cv.hline(8, 24, 17, "D")
    cv.hline(8, 24, 18, "K")
    post(cv, 8, 16, 27)
    post(cv, 22, 16, 27, right=True)
    cv.set(9, 17, "K")
    cv.set(23, 17, "K")
    return cv.rows()


def option_b():
    """B: a timber lean-to over the front: a shingled pent roof out from under the slate on two posts,
    the furnace mouth and its heaps in its shade."""
    cv = C(32, 32)
    slate_roof(cv, 0, 8)
    stack(cv, 25, 0)
    # the pent roof: shingles in courses, each course a little darker, the eave a beam
    for k, y in enumerate(range(9, 15)):
        cv.hline(0, 31, y, "M" if k % 2 == 0 else "L")
        for x in range((k * 3) % 4, 32, 4):
            cv.set(x, y, "S")
    cv.hline(0, 31, 9, "D")
    beam(cv, 0, 31, 15, pegs=(2, 29))
    # the wall in the lean-to's shade
    stone_wall(cv, 19, 26, seed=3)
    cv.hline(0, 31, 19, "w")
    for y in range(20, 27):
        for x in range(0, 32):
            if cv.g[y][x] == "i":
                cv.set(x, y, "j" if (x + y) % 5 else "w")
    ground_ledge(cv, 27)
    post(cv, 1, 19, 28)
    post(cv, 28, 19, 28, right=True)
    mouth(cv, 11, 21, 20, 26)
    return cv.rows()


def option_c():
    """C: a bloomery: a tall round stack of coursed stone rising through a timber shed's shingled roof,
    the shed's front planked between its posts, the furnace mouth glowing at the stack's foot."""
    cv = C(32, 48)
    # the shed roof, shingles seen from above
    cv.rect(0, 16, 31, 28, "M")
    for k, y in enumerate(range(17, 28, 2)):
        cv.hline(1, 30, y, "L")
        for x in range((k * 3) % 5, 32, 5):
            cv.set(x, y + 1, "S")
    cv.hline(1, 30, 16, "K")
    cv.vline(0, 17, 28, "K")
    cv.vline(31, 17, 28, "K")
    beam(cv, 0, 31, 29, pegs=(1, 30))
    # the planked front between the posts
    cv.rect(0, 33, 31, 42, "M")
    for x in range(3, 31, 3):
        cv.vline(x, 33, 42, "S")
    cv.hline(0, 31, 33, "D")
    ground_ledge(cv, 43)
    post(cv, 0, 32, 44)
    post(cv, 29, 32, 44, right=True)
    # the stack: round, tapering, coursed, a rim at the top, rising from the ground through the roof
    for y in range(1, 43):
        half = 4 if y < 12 else (5 if y < 24 else 6)
        x0, x1 = 16 - half, 15 + half
        cv.hline(x0, x1, y, "o")
        cv.set(x0, y, "u")
        cv.set(x1, y, "u")
        cv.set(x0 + 1, y, "s")
        cv.set(x1 - 1, y, "p")
        if y % 4 == 0:
            cv.hline(x0 + 1, x1 - 1, y, "p")
            cv.set(x0 + 1, y, "t")
        elif y % 4 == 2:
            for x in range(x0 + 2 + (y // 4) % 3, x1 - 1, 3):
                cv.set(x, y, "p")
    cv.hline(11, 20, 0, "u")
    cv.hline(11, 20, 1, "t")
    cv.hline(12, 19, 1, "l")
    cv.hline(11, 20, 2, "s")
    cv.set(11, 1, "u")
    cv.set(20, 1, "u")
    # where the stack meets the roof, a shadow on the shingles
    cv.hline(9, 22, 28, "D")
    mouth(cv, 11, 20, 36, 42)
    return cv.rows()


OPTIONS = {
    "C": ("smelter_c", option_c, "Option C: a bloomery, a round stone stack rising through a timber shed's shingled roof, its front planked, the mouth at the stack's foot (STRUCTURES.smelter)"),
}


def check(rows):
    w = len(rows[0])
    for r in rows:
        assert len(r) == w, (len(r), w)
        for ch in r:
            assert ch == "." or ch in PAL, ch


def gd(name, rows, comment):
    used = sorted({ch for r in rows for ch in r if ch != "."})
    pal = ", ".join('"%s": "%s"' % (k, PAL[k]) for k in used)
    out = "\t# %s\n\t\"%s\": {\"pal\": {%s}, \"rows\": [\n" % (comment, name, pal)
    for r in rows:
        out += "\t\t\"%s\",\n" % r
    return out + "\t]},\n"


def main():
    import os
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "view", "tile_art.gd")
    src = open(path).read()
    a = src.index("\t# ---- 1.3 (smelter_frame)")
    a = src.index("\n", a) + 1
    b = src.index("\t# ---- end smelter_frame ----")
    block = ""
    for k in sorted(OPTIONS):
        name, fn, comment = OPTIONS[k]
        rows = fn()
        check(rows)
        block += gd(name, rows, comment)
    open(path, "w").write(src[:a] + block + src[b:])
    print("spliced", ", ".join(sorted(OPTIONS)))


if __name__ == "__main__":
    main()
