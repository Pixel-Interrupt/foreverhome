#!/usr/bin/env python3
"""1.2 (shrine_art): the god's temple options (TileArt.TEMPLE_LOOKS A, B, and C), drawn pixel by pixel
in the land sheet's colours, each with its own snow for winter, and spliced into game/view/tile_art.gd's
DRAWN between its shrine_art markers. Run it again after changing a drawing here:

    python3 scripts/temple120_rows.py            # rewrites the rows in game/view/tile_art.gd

then look at them with game/tools/mock_temple120.gd. TileArt.TEMPLE_LOOK picks the one the map draws."""
import math
import random
import sys

W, H = 48, 64


class C:
    def __init__(self, w=W, h=H):
        self.w, self.h = w, h
        self.g = [["."] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.g[y][x]
        return "."

    def rect(self, x0, y0, x1, y1, c):   # inclusive
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)

    def hline(self, x0, x1, y, c):
        self.rect(x0, y, x1, y, c)

    def vline(self, x, y0, y1, c):
        self.rect(x, y0, x, y1, c)

    def poly(self, pts, c):
        ys = [p[1] for p in pts]
        for y in range(int(min(ys)), int(max(ys)) + 1):
            yc = y + 0.5
            xs = []
            n = len(pts)
            for i in range(n):
                (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % n]
                if (y0 <= yc < y1) or (y1 <= yc < y0):
                    xs.append(x0 + (yc - y0) * (x1 - x0) / (y1 - y0))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                for x in range(int(math.ceil(xs[i] - 0.5)), int(math.floor(xs[i + 1] - 0.5)) + 1):
                    self.set(x, y, c)

    def disc(self, cx, cy, r, c):
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                    self.set(x, y, c)

    def outline(self, inside, line):
        """Every pixel of a char in `inside` touching transparency (4-way) becomes `line`."""
        out = []
        for y in range(self.h):
            for x in range(self.w):
                if self.g[y][x] in inside:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        if self.get(x + dx, y + dy) == ".":
                            out.append((x, y))
                            break
        for x, y in out:
            self.g[y][x] = line

    def rows(self):
        return ["".join(r) for r in self.g]


def gd(name, pal, rows, comment):
    s = "\t# %s\n" % comment
    s += '\t"%s": {"pal": {%s}, "rows": [\n' % (name, ", ".join('"%s": "%s"' % (k, v) for k, v in pal.items()))
    s += ",\n".join('\t\t"%s"' % r for r in rows)
    s += "]},\n"
    return s


def check(pal, rows):
    used = set("".join(rows)) - {"."}
    miss = used - set(pal)
    assert not miss, miss
    assert len(rows) == H and all(len(r) == W for r in rows), (len(rows), set(len(r) for r in rows))


# ---- shared palettes (the land sheet's own colours) ----------------------------------------------
THATCH = {"t": "d6b25e", "T": "ead08a", "u": "dfbf6d", "v": "c7a24f", "w": "b8913f", "x": "94742f", "X": "6e5422"}
STONE = {"s": "a3a39c", "S": "b8b8b1", "m": "96968f", "n": "7f7f78", "N": "62625d", "K": "4e4f4a"}
WOOD = {"a": "b98b5e", "A": "c8a480", "b": "9c7650", "B": "8f673f", "o": "5e4128", "O": "3e2c1b", "p": "a87e54"}
GOLD = {"y": "ffd84a", "Y": "d9b64e", "z": "a8862e"}
DOOR = {"d": "3a2e26", "D": "2a201a"}
FIRE = {"f": "e2701c", "F": "ffd84a", "r": "c0302a"}
EARTH = {"e": "6b5238", "E": "8a6a48", "g": "4f7d36"}


def thatch_fill(c, test, top, seed):
    """Thatch over every pixel where test(x, y): courses 4 rows deep, lit at their top, straw strokes."""
    rnd = random.Random(seed)
    for y in range(c.h):
        for x in range(c.w):
            if not test(x, y):
                continue
            k = (y - top) % 4
            ch = "t"
            if k == 0:
                ch = "u"
            elif k == 3:
                ch = "v"
            h = (x * 7 + y * 13 + seed) % 11
            if k in (1, 2) and h == 0 and (x + y) % 3 == 0:
                ch = "w"
            elif k == 0 and h == 3:
                ch = "T"
            c.set(x, y, ch)


def sun(c, cx, cy):
    """The gilt sun: a disc with rays, 9 x 9."""
    c.disc(cx, cy, 2.6, "Y")
    for x, y in ((cx - 1, cy - 2), (cx - 2, cy - 1), (cx - 1, cy - 1)):
        c.set(x, y, "y")
    c.set(cx, cy - 1, "y")
    for dx, dy in ((0, -4), (0, 3), (-4, 0), (3, 0), (-3, -3), (2, -3), (-3, 2), (2, 2)):
        c.set(cx + dx, cy + dy, "Y")
    c.set(cx, cy + 1, "z")
    c.set(cx + 1, cy, "z")
    c.set(cx + 1, cy + 1, "z")


# ---- B: a stone temple under a thatched hipped roof --------------------------------------------
def option_b():
    c = C()
    eave = 33
    # Walls: rough coursed stone, x 2..45, rows eave-1 .. 62
    wall_l, wall_r = 2, 45
    rnd = random.Random(5)
    y = eave
    row_i = 0
    while y <= 61:
        hgt = 4 if row_i % 2 == 0 else 3
        x = wall_l + (row_i * 3) % 5
        c.rect(wall_l, y, wall_r, min(y + hgt - 1, 61), "s")
        c.hline(wall_l, wall_r, min(y + hgt - 1, 61), "n")   # the bed joint
        xs = wall_l + (2 if row_i % 2 else 0)
        while xs <= wall_r:
            wdt = 4 + (xs * 5 + row_i * 3) % 4
            c.vline(min(xs + wdt, wall_r), y, min(y + hgt - 1, 61), "n")
            c.hline(xs + 1, min(xs + wdt - 1, wall_r), y, "S")   # the stone's lit top
            if (xs + row_i) % 3 == 0:
                c.set(xs + wdt - 1, y + hgt - 2, "m")
            xs += wdt + 1
        y += hgt
        row_i += 1
    # A plinth of bigger dark stones
    c.rect(wall_l - 1, 60, wall_r + 1, 62, "m")
    for xs in range(wall_l - 1, wall_r + 2, 6):
        c.vline(xs, 60, 62, "N")
    c.hline(wall_l - 1, wall_r + 1, 60, "s")
    c.hline(wall_l - 1, wall_r + 1, 63, "K")
    # Corner quoins, lighter, and the wall's outline
    for yq in range(eave, 60, 4):
        c.rect(wall_l, yq, wall_l + 2, yq + 1, "S")
        c.rect(wall_r - 2, yq + 2, wall_r, yq + 3, "m")
    c.vline(wall_l - 1, eave, 59, "K")
    c.vline(wall_r + 1, eave, 59, "K")
    c.vline(wall_l - 2, 60, 63, "K")
    c.vline(wall_r + 2, 60, 63, "K")
    # The door: a round-headed arch of voussoirs, a plank door in it
    dl, dr, dt = 18, 29, 44
    c.rect(dl - 2, dt - 2, dr + 2, 61, "S")      # the arch's stones
    c.disc(23.5 + 0.5, dt + 4, 7.6, "S")
    for (x, yv) in ((dl - 2, dt + 3), (dr + 2, dt + 3), (dl - 1, dt - 1), (dr + 1, dt - 1), (23, dt - 4), (24, dt - 4), (20, dt - 3), (27, dt - 3)):
        c.set(x, yv, "n")
    c.rect(dl, dt + 2, dr, 61, "B")
    c.disc(24, dt + 4, 5.6, "B")
    c.rect(dl, dt + 4, dr, 61, "B")
    for yy in range(dt - 2, 62):
        for xx in range(dl, dr + 1):
            if c.get(xx, yy) == "B":
                k = (xx - dl) % 4
                c.set(xx, yy, "a" if k == 1 else ("b" if k == 3 else "p"))
    for yy in range(dt - 2, 62):   # the door's dark edge
        for xx in range(dl - 1, dr + 2):
            if c.get(xx, yy) in "apb" and (c.get(xx - 1, yy) == "S" or c.get(xx + 1, yy) == "S" or c.get(xx, yy - 1) == "S"):
                c.set(xx, yy, "o")
    for yy in (dt + 5, 55):   # iron straps
        for xx in range(dl, dr + 1):
            if c.get(xx, yy) in "apb":
                c.set(xx, yy, "O")
    c.set(dr - 2, 51, "Y")    # the ring
    c.set(dr - 2, 52, "z")
    c.vline(23, dt + 1, 61, "o")
    c.vline(24, dt + 1, 61, "o")
    # The step
    c.rect(dl - 3, 61, dr + 3, 63, "S")
    c.hline(dl - 3, dr + 3, 62, "m")
    c.hline(dl - 3, dr + 3, 63, "K")
    c.vline(dl - 4, 61, 63, "K")
    c.vline(dr + 4, 61, 63, "K")
    # Fire bowls on squat stone posts either side of the door
    for bx in (8, 36):
        c.rect(bx, 54, bx + 3, 60, "m")
        c.vline(bx, 54, 60, "S")
        c.vline(bx + 4, 54, 60, "K")
        c.vline(bx - 1, 54, 60, "K")
        c.rect(bx - 2, 51, bx + 5, 53, "B")    # the bowl, bronze
        c.hline(bx - 2, bx + 5, 51, "Y")
        c.hline(bx - 1, bx + 4, 53, "o")
        c.set(bx - 2, 53, "."), c.set(bx + 5, 53, ".")
        c.set(bx - 3, 51, "o"), c.set(bx + 6, 51, "o")
        c.set(bx - 2, 52, "o"), c.set(bx + 5, 52, "o")
        flame = ["..F..", ".fFf.", "fFyFf", "rfFfr"]
        for j, row in enumerate(flame):
            for i, ch in enumerate(row):
                if ch != ".":
                    c.set(bx - 1 + i, 47 + j, {"F": "F", "f": "f", "y": "F", "r": "r"}[ch])
    # Two slit windows, glowing
    for wx in (11, 35):
        c.rect(wx, 38, wx + 1, 44, "d")
        c.vline(wx, 39, 43, "f")
        c.set(wx + 1, 39, "r")
        c.hline(wx - 1, wx + 2, 37, "S")
        c.hline(wx - 1, wx + 2, 45, "n")
    # The gilt sun set in the wall over the door
    sun(c, 24, 38)
    # The roof: hipped thatch, a short ridge, deep eaves overhanging the wall
    roof = [(9, 4), (38, 4), (47.5, eave + 1), (0, eave + 1)]
    tmp = C()
    tmp.poly(roof, "#")
    thatch_fill(c, lambda x, y: tmp.get(x, y) == "#", 4, 3)
    # the hips: a darker line down each corner
    for y in range(5, eave + 1):
        t = (y - 4) / (eave + 1 - 4)
        xl = int(9 + t * (0 - 9) + 3 + t * 6)
        xr = int(38 + t * (47.5 - 38) - 3 - t * 6)
        c.set(xl, y, "w")
        c.set(xr, y, "w")
        # right of the right hip: shaded
        for x in range(xr + 1, 48):
            if tmp.get(x, y) == "#" and c.get(x, y) in "tuT":
                c.set(x, y, "v")
            elif tmp.get(x, y) == "#" and c.get(x, y) == "v":
                c.set(x, y, "w")
    # the bound ridge
    c.rect(10, 3, 37, 5, "w")
    c.hline(10, 37, 3, "v")
    for x in range(12, 37, 4):
        c.vline(x, 3, 5, "x")
    # the eave: cut straw, thick and dark, a shadow under it on the wall
    c.hline(0, 47, eave, "w")
    c.hline(0, 47, eave + 1, "x")
    for x in range(0, 48, 3):
        c.set(x, eave + 1, "w")
    c.hline(wall_l, wall_r, eave + 2, "N")
    c.hline(wall_l, wall_r, eave + 3, "n")
    sun_y = 38   # re-lay the sun's top rows if the shadow crossed them
    sun(c, 24, sun_y)
    # A gilt finial on the ridge's middle: a short pole with a small sun
    c.vline(23, 0, 3, "o")
    c.vline(24, 0, 3, "z")
    c.rect(22, 0, 25, 1, "Y")
    c.set(23, 0, "y"), c.set(22, 1, "z"), c.set(25, 1, "z")
    c.set(21, 0, "."), c.set(26, 0, ".")
    # outline the roof's sides and top
    for y in range(3, eave + 2):
        for x in range(48):
            if c.get(x, y) in THATCH and (c.get(x - 1, y) == "." or c.get(x + 1, y) == "." or c.get(x, y - 1) == "."):
                c.set(x, y, "X")
    pal = {}
    for d in (THATCH, STONE, WOOD, GOLD, DOOR, FIRE):
        pal.update(d)
    return pal, c.rows()


# ---- A: a timber hall, its gable to the front, shingled, carved horns where the bargeboards cross --
ROOF = {"h": "e0ab79", "H": "d29d6c", "i": "c58f5c", "I": "bd8958", "j": "b88453", "J": "8d6640"}


def option_a():
    c = C()
    eave = 42
    apex_y, back_y, side_y = 17, 2, 26
    # The roof's two planes, above the gable: left lit, right in shade
    c.poly([(24, back_y), (48, side_y), (48, eave + 1), (0, eave + 1), (0, side_y)], "o")   # nothing shows through
    left = [(24, back_y), (24, apex_y), (0, eave), (0, side_y)]
    right = [(24, back_y), (48, side_y), (48, eave), (24, apex_y)]
    tl, tr = C(), C()
    tl.poly(left, "#")
    tr.poly(right, "#")
    for y in range(H):
        for x in range(W):
            for t, lit in ((tl, True), (tr, False)):
                if t.get(x, y) != "#":
                    continue
                # shingle courses run parallel to the gable's edge, 3 px apart, staggered
                d = (y - apex_y) - (24 - x) if lit else (y - apex_y) - (x - 24)
                k = d % 3
                course = d // 3
                ch = ("h" if k == 0 else "H") if lit else ("I" if k == 0 else "j")
                along = (x + y) if lit else (y - x)
                if k == 2 and (along + course * 2) % 5 == 0:
                    ch = "i" if lit else "J"
                c.set(x, y, ch)
    # the ridge
    c.vline(23, back_y, apex_y, "J")
    c.vline(24, back_y, apex_y, "i")
    # The gable face: upright planks, the gilt sun in it
    tg = C()
    tg.poly([(24, apex_y + 1), (24 + eave - apex_y - 1, eave), (24 - (eave - apex_y - 1), eave)], "#")
    for y in range(H):
        for x in range(W):
            if tg.get(x, y) == "#":
                k = (x - 2) % 4
                c.set(x, y, "a" if k in (1, 2) else ("A" if k == 0 else "b"))
    # a shadow under the bargeboards
    for y in range(apex_y + 2, eave):
        for x in range(W):
            if tg.get(x, y) == "#" and (tg.get(x - 1, y - 1) != "#" or tg.get(x + 1, y - 1) != "#"):
                c.set(x, y, "B")
    sun(c, 24, 31)
    # The bargeboards: broad dark boards down each edge of the gable, crossing above the apex into
    # carved horns that curl outward
    for i in range(-3, 27):
        y = apex_y + i
        for w in range(3):
            xl = 24 - i - 1 + w - 1
            xr = 23 + i + 1 - w + 1
            col = "o" if w != 1 else "p"
            if y >= apex_y - 3:
                c.set(xl, y, col)
                c.set(xr, y, col)
    for i in range(0, 8):   # the horns: the boards run on past the apex, crossed
        for dx in (0, 1, 2):
            c.set(23 + i + dx, apex_y - 1 - i, "O" if dx == 2 else "o")
            c.set(24 - i - dx, apex_y - 1 - i, "O" if dx == 2 else "o")
        c.set(24 + i, apex_y - 1 - i, "p")
        c.set(23 - i, apex_y - 1 - i, "p")
    for (x, y) in ((33, 9), (34, 9), (34, 10), (34, 11), (33, 11), (14, 9), (13, 9), (13, 10), (13, 11), (14, 11)):   # curled tips
        c.set(x, y, "o")
    c.set(33, 10, "Y"), c.set(14, 10, "Y")
    c.set(24, apex_y - 1, "Y"), c.set(23, apex_y - 1, "Y")   # a gilt boss where they cross
    # carved dots along the boards
    for i in range(2, 26, 3):
        c.set(24 - i - 1, apex_y + i, "A")
        c.set(23 + i + 1, apex_y + i, "A")
    # The eave: the planes' lower edge, dark, with a shadow along the wall's top
    c.hline(0, 47, eave, "J")
    c.hline(0, 47, eave + 1, "O")
    # The wall: dark posts, planks between, a stone sill
    wl, wr = 2, 45
    for y in range(eave + 2, 62):
        for x in range(wl, wr + 1):
            k = (x - wl) % 3
            c.set(x, y, "a" if k == 0 else ("p" if k == 1 else "b"))
    for px in (wl, 12, 35, wr):
        c.rect(px, eave + 2, px + 1, 61, "o")
        c.vline(px, eave + 2, 61, "B")
    c.hline(wl, wr, eave + 2, "O")
    c.hline(wl, wr, 52, "B")   # a rail
    c.rect(wl - 1, 61, wr + 1, 62, "S")
    c.hline(wl - 1, wr + 1, 62, "s")
    c.hline(wl - 1, wr + 1, 63, "K")
    # Shuttered windows, lit
    for wx in (6, 38):
        c.rect(wx, 47, wx + 3, 50, "d")
        c.rect(wx + 1, 48, wx + 2, 49, "f")
        c.set(wx + 1, 48, "F")
        c.hline(wx - 1, wx + 4, 46, "O")
        c.hline(wx - 1, wx + 4, 51, "O")
    # The doors: two leaves under a carved lintel, the posts either side carved and gilt-knotted
    dl, dr = 19, 28
    c.rect(dl - 3, eave + 3, dr + 3, 61, "o")
    c.rect(dl, 47, dr, 61, "B")
    for x in range(dl, dr + 1):
        if (x - dl) % 3 == 1:
            c.vline(x, 47, 61, "b")
    c.vline(23, 47, 61, "O")
    c.vline(24, 47, 61, "o")
    c.hline(dl, dr, 51, "O")
    c.hline(dl, dr, 57, "O")
    c.set(22, 54, "Y"), c.set(25, 54, "Y")
    c.hline(dl - 3, dr + 3, eave + 3, "O")
    for py in range(eave + 4, 61, 3):
        c.set(dl - 2, py, "Y" if py == 50 else "A")
        c.set(dr + 2, py, "Y" if py == 50 else "A")
    # The step
    c.rect(dl - 2, 62, dr + 2, 63, "S")
    c.hline(dl - 2, dr + 2, 63, "m")
    # outline the roof's top and sides
    for y in range(0, eave + 1):
        for x in range(48):
            if c.get(x, y) in ROOF and (c.get(x - 1, y) == "." or c.get(x + 1, y) == "." or c.get(x, y - 1) == "."):
                c.set(x, y, "J")
    c.vline(0, side_y, eave + 1, "J")
    c.vline(47, side_y, eave + 1, "J")
    c.vline(wl - 1, eave + 2, 60, "O")
    c.vline(wr + 1, eave + 2, 60, "O")
    pal = {}
    for d in (ROOF, STONE, WOOD, GOLD, DOOR, FIRE):
        pal.update(d)
    return pal, c.rows()


# ---- C: a ring of standing stones round a small round sanctum under a cone of thatch -------------
MOSS = {"g": "4f7d36", "G": "79b041", "e": "8a6a48", "E": "a08a62", "q": "7d6b4d"}


def standing_stone(c, x0, base, w, h, seed):
    """A rough upright stone, its foot at row `base`, lit from the left, lichened."""
    top = base - h
    for y in range(top, base + 1):
        inset = 0
        if y == top:
            inset = 2 if w > 4 else 1
        elif y == top + 1:
            inset = 1
        tilt = (seed % 3 - 1) if y < top + h // 2 else 0
        xa, xb = x0 + inset + tilt, x0 + w - 1 - inset + tilt
        for x in range(xa, xb + 1):
            ch = "s"
            if x == xa:
                ch = "S"
            elif x >= xb - 1:
                ch = "n"
            c.set(x, y, ch)
        c.set(xa - 1, y, "K")
        c.set(xb + 1, y, "K")
        if y == top:
            for x in range(xa, xb + 1):
                c.set(x, y - 1, "K")
    c.hline(x0 - 1, x0 + w, base + 1, "N")
    rnd = random.Random(seed)
    for _ in range(2):
        lx = x0 + 1 + rnd.randrange(max(1, w - 2))
        ly = top + 3 + rnd.randrange(max(1, h - 5))
        c.set(lx, ly, "G"), c.set(lx + 1, ly, "g")
    c.set(x0 + w // 2, top + h // 3, "m")


def option_c():
    c = C()
    cx, cy, rx, ry = 24, 47, 21, 12
    # trodden earth inside the ring
    for y in range(H):
        for x in range(W):
            if ((x + 0.5 - cx) / (rx + 1)) ** 2 + ((y + 0.5 - cy) / (ry + 3)) ** 2 <= 1:
                c.set(x, y, "E" if (x * 3 + y * 5) % 13 else "e")
    # stones round the ring: (angle in degrees, 90 = nearest the viewer), width, height
    ring = [(242, 4, 11), (298, 4, 12), (182, 5, 12), (358, 5, 13), (138, 5, 14), (42, 5, 15)]
    placed = []
    for ang, w, h in ring:
        a = math.radians(ang)
        placed.append((cy + ry * math.sin(a), int(round(cx + rx * math.cos(a) - w / 2)), int(round(cy + ry * math.sin(a))), w, h, ang))
    placed.sort()
    hw, base, eave_y, tip = 7, 52, 30, 5      # the drum's half width, its foot, the cone's foot, its point
    cone_hw = 11

    def sanctum():
        for y in range(eave_y - 2, base + 3):
            for x in range(cx - hw, cx + hw):
                foot = base + 2 * math.sqrt(max(0.0, 1 - ((x + 0.5 - cx) / hw) ** 2))
                if y > foot:
                    continue
                k = (y - eave_y) % 4
                ch = "s"
                if k == 3:
                    ch = "n"
                elif k == 0:
                    ch = "S"
                if (x + (y // 4) * 3) % 5 == 0 and k != 3:
                    ch = "n"
                if x >= cx + hw - 3:   # the drum's shaded side
                    ch = {"S": "s", "s": "m", "n": "N"}[ch]
                if x in (cx - hw, cx + hw - 1):
                    ch = "K"
                c.set(x, y, ch)
        for x in range(cx - hw, cx + hw):
            c.set(x, int(base + 2 * math.sqrt(max(0.0, 1 - ((x + 0.5 - cx) / hw) ** 2))) + 1, "K")
        # the door: round-headed, planked
        dt = base - 12
        for y in range(dt, base + 3):
            for x in range(cx - 3, cx + 3):
                if y >= dt + 3 or (x + 0.5 - cx) ** 2 + (y + 0.5 - (dt + 3)) ** 2 <= 9:
                    if y <= base + 2 * math.sqrt(max(0.0, 1 - ((x + 0.5 - cx) / hw) ** 2)):
                        c.set(x, y, "a" if (x - cx) % 3 == 1 else "p")
        for y in range(dt - 1, base + 3):
            for x in range(cx - 4, cx + 4):
                if c.get(x, y) in "ap" and (c.get(x - 1, y) not in "ap" or c.get(x + 1, y) not in "ap" or c.get(x, y - 1) not in "ap"):
                    c.set(x, y, "o")
        c.vline(cx - 1, dt + 1, base + 1, "o")
        c.set(cx + 1, base - 4, "Y")
        sun(c, cx, dt - 5)
        # the cone of thatch, its foot a curve over the drum
        for y in range(tip, eave_y + 4):
            for x in range(cx - cone_hw - 1, cx + cone_hw + 1):
                half = (y - tip) / (eave_y - tip) * cone_hw
                foot = eave_y + 2 * math.sqrt(max(0.0, 1 - ((x + 0.5 - cx) / (cone_hw + 0.5)) ** 2))
                if abs(x + 0.5 - cx) <= half + 0.3 and y <= foot:
                    k = (y - tip) % 4
                    ch = "u" if k == 0 else ("v" if k == 3 else "t")
                    if x + 0.5 - cx > half * 0.35:
                        ch = {"u": "t", "t": "v", "v": "w"}[ch]
                    if (x * 7 + y * 13) % 11 == 0 and k in (1, 2):
                        ch = "w"
                    c.set(x, y, ch)
        for x in range(cx - cone_hw - 1, cx + cone_hw + 1):
            foot = int(eave_y + 2 * math.sqrt(max(0.0, 1 - ((x + 0.5 - cx) / (cone_hw + 0.5)) ** 2)))
            if c.get(x, foot) in THATCH:
                c.set(x, foot, "x")
                if cx - hw < x < cx + hw - 1:
                    c.set(x, foot + 1, "N")
        for y in range(tip, eave_y + 4):
            for x in range(W):
                if c.get(x, y) in THATCH and c.get(x, y) != "x" and (c.get(x - 1, y) not in THATCH or c.get(x + 1, y) not in THATCH or c.get(x, y - 1) not in THATCH):
                    c.set(x, y, "X")
        # the gilt finial
        c.vline(cx, 0, tip, "o")
        c.rect(cx - 1, 0, cx + 1, 1, "Y")
        c.set(cx - 1, 0, "y")
        c.set(cx + 1, 1, "z")

    drawn = False
    for by, x0, sb, w, h, ang in placed:
        if sb > base and not drawn:
            sanctum()
            drawn = True
        standing_stone(c, x0, min(sb, 61), w, h, ang)
    if not drawn:
        sanctum()
    # a flat stone before the door
    c.rect(cx - 4, base + 3, cx + 3, base + 4, "S")
    c.hline(cx - 4, cx + 3, base + 4, "m")
    pal = {}
    for d in (THATCH, STONE, WOOD, GOLD, DOOR, MOSS):
        pal.update(d)
    return pal, c.rows()


SNOW = {"c": "f0f5ff", "C": "d8dee8", "k": "b8c0cc"}


def snow_over(rows, roof_chars, lo, hi, shade_from=None, seed=1):
    """A look's own winter (TileArt.winter_dress): snow laid over the roof (its pixels in `roof_chars`)
    down to a ragged edge between rows `lo` and `hi`; columns past `shade_from` in shade."""
    out = [["."] * W for _ in range(H)]
    for x in range(W):
        mid = (lo + hi) / 2.0
        amp = (hi - lo) / 2.0
        edge = int(round(mid + amp * (0.6 * math.sin(x * 0.55 + seed) + 0.4 * math.sin(x * 1.7 + seed * 2))))
        if (x * 7 + seed) % 9 == 0:
            edge += 2   # an icicle of snow hanging lower
        for y in range(H):
            ch = rows[y][x]
            if ch not in roof_chars or y > edge:
                continue
            top = y == 0 or rows[y - 1][x] not in roof_chars
            side = (x == 0 or rows[y][x - 1] not in roof_chars) or (x == W - 1 or rows[y][x + 1] not in roof_chars)
            c = "c"
            if shade_from is not None and x >= shade_from:
                c = "C"
            if side and not top:
                c = "C" if c == "c" else "k"
            if y == edge and c == "C":
                c = "k"
            elif y == edge:
                c = "C"
            if y > edge - 6 and y < edge and (x * 13 + y * 7 + seed) % 17 == 0:
                continue   # the thatch showing through
            out[y][x] = c
    return ["".join(r) for r in out]


OPTIONS = {
    "A": ("god_temple_a", option_a, "Option A: a timber hall, its shingled gable to the front, the bargeboards crossing above it in carved horns, a gilt sun in the gable, the double doors between carved posts (TEMPLE_LOOKS.A)"),
    "B": ("god_temple_b", option_b, "Option B: a stone temple under a hipped thatch roof, a gilt sun on the ridge and over the round-headed door, fire bowls either side (TEMPLE_LOOKS.B)"),
    "C": ("god_temple_c", option_c, "Option C: a ring of standing stones round a small round sanctum, coursed stone under a cone of thatch, a gilt sun on its point and over its door (TEMPLE_LOOKS.C)"),
}


WINTER = {   # the roof's chars, the snow's ragged edge (rows), where its shade begins
    "A": (set(ROOF), 18, 26, 25),
    "B": (set(THATCH), 22, 28, 37),
    "C": (set(THATCH), 18, 24, 27),
}


def main():
    import os
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "view", "tile_art.gd")
    src = open(path).read()
    a = src.index("\t# ---- 1.2 (shrine_art)")
    a = src.index("\n", a) + 1
    b = src.index("\t# ---- end shrine_art ----")
    block = ""
    for k in sorted(OPTIONS):
        name, fn, comment = OPTIONS[k]
        pal, rows = fn()
        check(pal, rows)
        block += gd(name, pal, rows, comment)
        chars, lo, hi, shade = WINTER[k]
        snow = snow_over(rows, chars, lo, hi, shade, ord(k))
        check(SNOW, snow)
        block += gd(name + "_snow", SNOW, snow, "...its snow in winter (TEMPLE_LOOKS.%s's \"winter\")" % k)
    open(path, "w").write(src[:a] + block + src[b:])
    print("spliced", ", ".join(sorted(OPTIONS)))


if __name__ == "__main__":
    main()
