#!/usr/bin/env python3
"""Draw the slice region: game/data/maps/slice_region/terrain.txt.

The slice plan asks for one small hand-made region (~256 x 256): the homestead site,
woods for foraging and firewood, a stream for water, and a village ~150 tiles away
(~15 real seconds of walking). This script lays those features out on purpose and uses
seeded noise only for texture (where the trees thin out, where the meadows are), so
the map is the same every run. Its output, terrain.txt, is the data the game reads: edit
that by hand for small changes, or change this and re-run it.

    python3 scripts/make_slice_map.py          # writes terrain.txt, prints a summary

Slice 7 ("the land grows"): the map is 384 x 320. The first 256 x 256 tiles are Vertical
Slice 1's region and are drawn by `build_old`, which must never change: worlds that
already exist have people, fields, piles and plans standing on those tiles, so `main`
refuses to write a terrain.txt whose old block differs from the committed one by a single
character. Everything new (the east, x >= 256, and the south, y >= 256) is drawn by `grow`
from its own noise, so nothing done there can disturb the old block.

Map characters are defined in game/data/terrain/ (the `char` of each terrain).
Structures and named places are in map.json beside terrain.txt.
"""
import json
import math
import random
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "data" / "maps" / "slice_region"
OLD = 256               # the old region is OLD x OLD: see build_old
W, H = 384, 320         # the whole map (slice 7)
HOME = (50, 128)        # centre of the homestead clearing
VILLAGE = (205, 122)    # centre of the village green
HERMIT = (78, 72)       # the hermit's clearing, deep in the woods north-east of the homestead (slice 4)
# Ore outcrops (slice 6, smithing): (centre x, centre y, half-width, half-height). Broken,
# walkable rock with iron in it, at the foot of the north-east ridge and on the open ground
# east of the brook: nowhere near a place, a structure or anyone's start tile.
OUTCROPS = ((176, 65, 5, 4), (200, 59, 5, 4), (226, 75, 5, 4))


class Noise:
    """Smooth value noise: a seeded lattice, bilinear with smoothstep, summed octaves."""

    def __init__(self, seed, cell):
        self.r = random.Random(seed)
        self.cell = cell
        self.grid = {}

    def _v(self, i, j):
        if (i, j) not in self.grid:
            self.grid[(i, j)] = self.r.random()
        return self.grid[(i, j)]

    def _one(self, x, y, cell):
        fx, fy = x / cell, y / cell
        i, j = math.floor(fx), math.floor(fy)
        tx, ty = fx - i, fy - j
        sx, sy = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = self._v(i, j) + (self._v(i + 1, j) - self._v(i, j)) * sx
        b = self._v(i, j + 1) + (self._v(i + 1, j + 1) - self._v(i, j + 1)) * sx
        return a + (b - a) * sy

    def at(self, x, y):
        return 0.6 * self._one(x, y, self.cell) + 0.3 * self._one(x + 999, y, self.cell / 2.5) \
            + 0.1 * self._one(x, y + 999, self.cell / 6)


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def stream_x(y, base, amp1, per1, amp2, per2):
    return base + amp1 * math.sin(y / per1) + amp2 * math.sin(y / per2 + 1.3)


def path_y(x):
    """The track from the homestead east to the village."""
    t = (x - HOME[0]) / (VILLAGE[0] - HOME[0])
    return round(HOME[1] + (VILLAGE[1] - HOME[1]) * t + 3 * math.sin(x / 17))


def build_old():
    """Vertical Slice 1's 256 x 256 region, exactly as it has always been drawn. Don't edit:
    even the order the noise is asked in matters (the lattice is filled lazily)."""
    W = H = OLD
    trees = Noise(11, 22)
    meadow = Noise(23, 18)
    rocks = Noise(37, 9)
    reeds = Noise(41, 4)
    berries = Noise(53, 5)
    g = [["." for _ in range(W)] for _ in range(H)]

    for y in range(H):
        for x in range(W):
            n = trees.at(x, y)
            edge = min(x, y, W - 1 - x, H - 1 - y)
            woods = 0.0
            # Homestead woods: north of the clearing, and south-west of it.
            if 18 <= x <= 84 and 62 <= y <= 116:
                woods = 0.25
            if 8 <= x <= 46 and 140 <= y <= 206:
                woods = 0.25
            # The old forest: a broad band the track runs through on its way east.
            if 102 <= x <= 168:
                woods = 0.3
            # Brackenford's copses: a village needs wood within reach (north-west, and east).
            if 174 <= x <= 196 and 84 <= y <= 104:
                woods = 0.32
            if 226 <= x <= 246 and 100 <= y <= 134:
                woods = 0.32
            if edge < 7:
                woods = 0.6  # the region's edge is deep forest
            if n + woods > 0.78:
                g[y][x] = "T"
            elif meadow.at(x, y) > 0.62:
                g[y][x] = ","
            if g[y][x] == "." and rocks.at(x, y) > 0.84 and edge >= 7:
                g[y][x] = "^"
            # A rocky ridge to the north-east.
            if 130 <= x <= 205 and 30 <= y <= 58 and rocks.at(x, y) + 0.25 > 0.8:
                g[y][x] = "^"

    # Ore outcrops: a blob each (the noise frays the edge), the same way the copses are
    # rectangles with a density. Walkable, so people mine and quarry standing on them.
    for cx, cy, rx, ry in OUTCROPS:
        for y in range(cy - ry, cy + ry + 1):
            for x in range(cx - rx, cx + rx + 1):
                d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
                if d <= 1 and rocks.at(x, y) + 0.5 * (1 - d) > 0.72:
                    g[y][x] = "%"

    # Berry thickets at forest edges, thicker near the homestead.
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            if g[y][x] != "T":
                continue
            open_side = any(g[y + dy][x + dx] in ".," for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            near_home = dist((x, y), HOME) < 45
            if open_side and berries.at(x, y) > (0.55 if near_home else 0.72):
                g[y][x] = "b"

    # The homestead clearing, the hermit's clearing and the village green.
    for y in range(H):
        for x in range(W):
            if dist((x, y), HOME) <= 8:
                g[y][x] = "," if meadow.at(x, y) > 0.55 else "."
            if dist((x, y), HERMIT) <= 3.5:
                g[y][x] = "," if meadow.at(x, y) > 0.6 else "."
            dx, dy = (x - VILLAGE[0]) / 15, (y - VILLAGE[1]) / 11
            if dx * dx + dy * dy <= 1:
                g[y][x] = "_"
            elif dx * dx + dy * dy <= 1.8 and g[y][x] in "Tb^":
                g[y][x] = "."  # fields around the village

    # Streams: the home stream (west) and the village's brook (east). Reeds on the banks.
    for y in range(H):
        for base, a1, p1, a2, p2 in ((63, 6, 23, 3, 7), (184, 5, 19, 2, 9)):
            cx = stream_x(y, base, a1, p1, a2, p2)
            for x in range(int(cx) - 1, int(cx) + 1):
                g[y][x] = "~"
            for x in (int(cx) - 2, int(cx) + 1):
                if 0 <= x < W and reeds.at(x, y) > 0.5 and g[y][x] != "~":
                    g[y][x] = "r"

    # The track, with a ford where it meets each stream.
    # Where it steps up or down a row, the column is filled so it stays 4-connected.
    prev = None
    for x in range(HOME[0] + 4, VILLAGE[0] - 12):
        y = path_y(x)
        rows = [y] if prev is None else range(min(prev, y), max(prev, y) + 1)
        for yy in rows:
            g[yy][x] = "=" if g[yy][x] in "~r=" else "#"
        prev = y
    return g


# ---- Slice 7: the land grows east and south ------------------------------------------------

EASTMERE = (318, 124)   # centre of Eastmere's green: a weavers' village on the lake's south-west shore
LAKE = (346, 98)        # centre of the mere (a broad body of stream tiles with reed beds round it)
LAKE_R = (22, 15)
COPSE = (301, 107, 5)   # Eastmere's one small wood (centre x, centre y, radius): it is poor in timber
HILL = (300, 286)       # the rocky hill in the south-east
HILL_R = (26, 16)
# Ore at the hill's foot (centre x, centre y, half-width, half-height), like OUTCROPS.
NEW_OUTCROPS = ((270, 284, 5, 4), (300, 266, 6, 4), (329, 291, 5, 4))
GLADE = (150, 290)      # a clearing deep in the southern forest


def is_new(x, y):
    return x >= OLD or y >= OLD


def road_y(x):
    """The east road: from the old region's edge through Eastmere to the map's east edge."""
    return EASTMERE[1] + round(2 * math.sin((x - OLD) / 13))


def track_x(y):
    """The track south from the homestead's woods to the map's south edge."""
    return 46 + round(3 * math.sin((y - OLD) / 11))


def outflow_x(y):
    """The stream out of the mere, running south off the map."""
    return 341 + 4 * math.sin(y / 15) + 2 * math.sin(y / 6 + 1)


def lake_d(x, y):
    dx, dy = (x - LAKE[0]) / LAKE_R[0], (y - LAKE[1]) / LAKE_R[1]
    return dx * dx + dy * dy


GATES = {"east": (W - 1, road_y(W - 1)), "south": (track_x(H - 1), H - 1)}


def grow(old):
    """The whole map: the old region untouched, new land east of it and south of it."""
    trees = Noise(111, 22)
    meadow = Noise(123, 18)
    rocks = Noise(137, 9)
    reeds = Noise(141, 4)
    berries = Noise(153, 5)
    shore = Noise(167, 7)
    g = [["." for _ in range(W)] for _ in range(H)]
    for y in range(OLD):
        g[y][:OLD] = old[y]
    new = [(x, y) for y in range(H) for x in range(W) if is_new(x, y)]

    for x, y in new:
        n = trees.at(x, y)
        # The new outer edges: east, south, and the north and west sides of the new strips.
        edge = min(W - 1 - x, H - 1 - y, y if x >= OLD else H, x if y >= OLD else W)
        woods = 0.0
        if y >= OLD:
            # The south is forest: deepest in the middle (wolves' country, far from anyone),
            # thinner towards the hill and the outflow in the east.
            woods = 0.45 if x < 70 else 0.62 - 0.45 * min(1.0, max(0.0, (x - 240) / 50))
        else:
            # East of the old region: its edge forest frays out into open country.
            if x - OLD < 4 + 22 * shore.at(x / 3, y / 3):
                woods = 0.6
            # The long wood between the two villages' meadows, south of the road.
            if 268 <= x <= 304 and 158 <= y <= 222:
                woods = max(woods, 0.3)
            # Hill woods in the far north-east, a long walk from Eastmere.
            if 266 <= x and 8 <= y <= 66:
                woods = max(woods, 0.27)
            # Woods east of the mere and its outflow.
            if x >= 352 and 130 <= y:
                woods = max(woods, 0.22)
        if dist((x, y), COPSE[:2]) <= COPSE[2]:
            woods = 0.42
        elif dist((x, y), EASTMERE) < 36:
            woods = -1.0  # Eastmere stands in open meadow: reeds and grass, no timber but the copse
        if edge < 7:
            woods = 0.6
        if n + woods > 0.78:
            g[y][x] = "T"
        elif meadow.at(x, y) > (0.5 if x >= OLD and y < OLD else 0.62):
            g[y][x] = ","
        if g[y][x] == "." and rocks.at(x, y) > 0.84 and edge >= 7:
            g[y][x] = "^"
        # The hill: solid rock at its heart, broken at the edges.
        hx, hy = (x - HILL[0]) / HILL_R[0], (y - HILL[1]) / HILL_R[1]
        hd = hx * hx + hy * hy
        if hd <= 1 and rocks.at(x, y) + 0.7 * (1 - hd) > 0.66:
            g[y][x] = "^"
        # The glade in the deep forest.
        if dist((x, y), GLADE) <= 6 + 3 * shore.at(x, y):
            g[y][x] = "," if meadow.at(x, y) > 0.45 else "."

    for cx, cy, rx, ry in NEW_OUTCROPS:
        for y in range(cy - ry, cy + ry + 1):
            for x in range(cx - rx, cx + rx + 1):
                d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
                if d <= 1 and rocks.at(x, y) + 0.5 * (1 - d) > 0.72:
                    g[y][x] = "%"

    # Berry thickets at the new forest's edges (never in Eastmere's copse: it has little enough).
    for x, y in new:
        if g[y][x] != "T" or not (0 < x < W - 1 and 0 < y < H - 1):
            continue
        open_side = any(g[y + dy][x + dx] in ".," for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if open_side and berries.at(x, y) > 0.72 and dist((x, y), EASTMERE) > 36:
            g[y][x] = "b"

    # Eastmere's green, and open ground round it.
    for x, y in new:
        dx, dy = (x - EASTMERE[0]) / 12, (y - EASTMERE[1]) / 9
        if dx * dx + dy * dy <= 1:
            g[y][x] = "_"
        elif dx * dx + dy * dy <= 1.8 and g[y][x] in "Tb^":
            g[y][x] = "."

    # The mere: open water with a frayed shore, reeds all round it and broad reed beds on the
    # village side (what Eastmere is rich in: thatch).
    for x, y in new:
        d = lake_d(x, y) + 0.35 * (shore.at(x, y) - 0.5)
        if g[y][x] == "_":
            continue
        if d <= 1:
            g[y][x] = "~"
        elif d <= 1.3 and reeds.at(x, y) > 0.3:
            g[y][x] = "r"
        elif d <= 1.9 and x < LAKE[0] and y > LAKE[1] - 4 and reeds.at(x, y) > 0.42:
            g[y][x] = "r"

    # Streams: the mere's outflow, and the two old streams running on south off the map.
    for y in range(LAKE[1], H):
        cx = outflow_x(y)
        for x in range(int(cx) - 1, int(cx) + 1):
            g[y][x] = "~"
        for x in (int(cx) - 2, int(cx) + 1):
            if reeds.at(x, y) > 0.5 and g[y][x] != "~":
                g[y][x] = "r"
    for y in range(OLD, H):
        for base, a1, p1, a2, p2 in ((63, 6, 23, 3, 7), (184, 5, 19, 2, 9)):
            cx = stream_x(y, base, a1, p1, a2, p2)
            for x in range(int(cx) - 1, int(cx) + 1):
                g[y][x] = "~"
            for x in (int(cx) - 2, int(cx) + 1):
                if reeds.at(x, y) > 0.5 and g[y][x] != "~":
                    g[y][x] = "r"

    # The east road, with a ford where it meets the outflow; it stops at the green's edge on
    # each side, as the old track does at Brackenford's.
    prev = None
    for x in range(OLD, W):
        y = road_y(x)
        rows = [y] if prev is None else range(min(prev, y), max(prev, y) + 1)
        for yy in rows:
            if g[yy][x] != "_":
                g[yy][x] = "=" if g[yy][x] in "~r=" else "#"
        prev = y
    # The south track.
    prev = None
    for y in range(OLD, H):
        x = track_x(y)
        cols = [x] if prev is None else range(min(prev, x), max(prev, x) + 1)
        for xx in cols:
            g[y][xx] = "=" if g[y][xx] in "~r=" else "#"
        prev = x
    return g


# ---- 0.18: the roads join -------------------------------------------------------------------
#
# Slice 7 left the old region untouched, so the east road began at its edge, thirty tiles of
# forest short of Brackenford, and the south track began a hundred and twenty tiles south of
# the homestead. These two stretches are the one change ever made inside the old region:
# road() is the complete list of old tiles that differ, and each becomes path (or a ford).

def road():
    """The joining stretches, as [(x, y)]: Brackenford's green east to the old edge, and the
    homestead's clearing south to it. Each is 4-connected and meets the slice 7 road it joins."""
    out = []
    # East: from the green's edge to where the east road starts.
    x0, x1 = VILLAGE[0] + 16, OLD - 1
    prev = None
    for x in range(x0, x1 + 1):
        t = (x - x0) / (x1 - x0)
        y = round(VILLAGE[1] + (road_y(OLD) - VILLAGE[1]) * t + 1.5 * math.sin((x - x0) / 5) * math.sin(math.pi * t))
        for yy in ([y] if prev is None else range(min(prev, y), max(prev, y) + 1)):
            out.append((x, yy))
        prev = y
    # South: from the clearing's edge to where the south track starts.
    y0, y1 = HOME[1] + 9, OLD - 1
    prev = None
    for y in range(y0, y1 + 1):
        t = (y - y0) / (y1 - y0)
        x = round(HOME[0] + (track_x(OLD) - HOME[0]) * t + 2 * math.sin((y - y0) / 9) * math.sin(math.pi * t))
        for xx in ([x] if prev is None else range(min(prev, x), max(prev, x) + 1)):
            out.append((xx, y))
        prev = x
    return out


def join(g):
    """Lays road() onto the map; returns its tiles."""
    tiles = road()
    on = set(tiles)
    for x, y in tiles:
        g[y][x] = "=" if g[y][x] in "~r=" else "#"
    return on


# ---- 0.25: the old edge is frayed -----------------------------------------------------------
#
# The old region ended in seven tiles of solid forest on every side. Its east and south
# sides are no longer edges, and that strip showed as a ruler-straight treeline against the
# open ground inside it (the player, 0.24: "really straight, artificially so"). Here the strip's
# inner edge becomes irregular: how deep the trees stand varies from one tile to twenty-three
# with a slow noise, so in places the wood reaches into the meadow and in places the meadow
# reaches almost to the old edge. Only forest, thicket, grass and meadow tiles change, and
# only into one another (all walkable: nothing is cut off, nothing built is touched); the
# places, their surroundings, the roads and the water are left alone.

FRAY_BAND = 24       # how far in from the old east and south edges anything can change
FRAY_RING = 7        # the old strip's depth


def fray_plan(old, meta):
    """{(x, y): new char} for the old-region tiles the fraying changes."""
    depth = Noise(307, 13)
    ground = Noise(311, 14)
    keep = set()
    for pl in meta["places"]:
        ax, ay, aw, ah = pl["area"]
        for y in range(ay - 3, ay + ah + 3):
            for x in range(ax - 3, ax + aw + 3):
                keep.add((x, y))
    for st in meta["structures"]:
        keep.add(tuple(st["pos"]))
    out = {}
    for y in range(OLD):
        for x in range(OLD):
            d = min(OLD - 1 - x, OLD - 1 - y)   # tiles in from the old east or south edge
            if d >= FRAY_BAND or (x, y) in keep or old[y][x] not in "T.,b":
                continue
            if x < FRAY_RING or y < FRAY_RING:
                continue                        # the north and west strips are still the map's edge
            n = min(1.0, max(0.0, (depth.at(x, y) - 0.3) / 0.4))   # the noise sits about its middle: stretch it
            want_trees = d < 1 + 22 * n
            c = old[y][x]
            if want_trees and c in ".,":
                out[(x, y)] = "T"
            elif not want_trees and c in "Tb" and d < FRAY_RING:
                out[(x, y)] = "," if ground.at(x, y) > 0.55 else "."
    return out


def fray(g, old, meta):
    plan = fray_plan(old, meta)
    for (x, y), c in plan.items():
        if g[y][x] == old[y][x]:               # (a joining road laid over it stays a road)
            g[y][x] = c
    return plan


WALKABLE = set(".,Tbr=#_%")


def reachable(g, a, b, walkable=WALKABLE):
    seen = {a}
    q = deque([a])
    while q:
        x, y = q.popleft()
        if (x, y) == b:
            return True
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < len(g[0]) and 0 <= n[1] < len(g) and n not in seen and g[n[1]][n[0]] in walkable:
                seen.add(n)
                q.append(n)
    return False


def footprints():
    """Structure type -> [w, h], from the structure definitions."""
    out = {}
    for path in sorted((ROOT / "game" / "data" / "structures").glob("*.json")):
        for d in json.loads(path.read_text())["structures"]:
            out[d["id"]] = d["footprint"]
    return out


def check(g, meta):
    """What must hold of the map and map.json together, before anything is written."""
    assert meta["size"] == [W, H], f"map.json says the map is {meta['size']}, this draws {[W, H]}"
    # Keep structures standing on ground (the whole footprint), not in a stream or on rock.
    fps = footprints()
    for s in meta["structures"]:
        x, y = s["pos"]
        w, h = fps[s["type"]]
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                assert g[yy][xx] in ".,_", f"{s['type']} at {s['pos']} is on '{g[yy][xx]}' at {(xx, yy)}"
    # And nobody starts on rock, in a stream, or anywhere they couldn't walk.
    for p in meta.get("people", []):
        for what in ("pos", "bed"):
            x, y = p[what]
            assert g[y][x] in WALKABLE, f"{p['id']}'s {what} {p[what]} is on '{g[y][x]}'"
    sx, sy = meta["spawn"]
    assert reachable(g, (sx, sy), VILLAGE), "the village can't be reached from the homestead"
    assert reachable(g, (sx, sy), HERMIT), "the hermit's clearing can't be reached from the homestead"
    assert reachable(g, (sx, sy), EASTMERE), "Eastmere can't be reached from the homestead"
    assert reachable(g, (sx, sy), GLADE), "the glade can't be reached from the homestead"
    for cx, cy, rx, ry in OUTCROPS + NEW_OUTCROPS:
        ore = [(x, y) for y in range(cy - ry, cy + ry + 1) for x in range(cx - rx, cx + rx + 1) if g[y][x] == "%"]
        assert len(ore) >= 12, f"the outcrop at {(cx, cy)} is only {len(ore)} tiles"
        assert any(reachable(g, (sx, sy), t) for t in ore), f"the outcrop at {(cx, cy)} can't be reached from the homestead"
        for pl in meta["places"]:
            ax, ay, aw, ah = pl["area"]
            assert not any(ax <= x < ax + aw and ay <= y < ay + ah for x, y in ore), f"the outcrop at {(cx, cy)} is inside {pl['id']}"
    # The gates (where the wider world arrives: slice 7) are path tiles on the map's edge,
    # they are the ones map.json records, and each can be walked to.
    gates = {gt["id"]: tuple(gt["pos"]) for gt in meta.get("gates", [])}
    assert gates == GATES, f"map.json's gates {gates} should be {GATES}"
    for name, (x, y) in GATES.items():
        assert g[y][x] == "#" and (x in (0, W - 1) or y in (0, H - 1)), f"the {name} gate {(x, y)} isn't a path tile on the edge"
        assert reachable(g, (sx, sy), (x, y)), f"the {name} gate can't be reached from the homestead"
    # Eastmere is poor in wood but not without it, and rich in reeds.
    near = [(x, y) for y in range(EASTMERE[1] - 25, EASTMERE[1] + 26) for x in range(EASTMERE[0] - 25, EASTMERE[0] + 26)]
    wood = sum(g[y][x] in "Tb" for x, y in near)
    reed = sum(g[y][x] == "r" for x, y in near)
    assert 12 <= wood <= 90, f"Eastmere has {wood} forest tiles within reach: it should be poor in wood, not without"
    assert reed >= 60, f"Eastmere has only {reed} reed tiles within reach"


def main():
    old = build_old()
    g = grow(old)
    out = OUT / "terrain.txt"
    # The world is forever: the old region must come out exactly as worlds already know it...
    assert [r[:OLD] for r in g[:OLD]] == old, "grow() changed the old region"
    # ...but for the roads that join it to the new land (0.18): path where there was ground.
    joined = join(g)
    meta = json.loads((OUT / "map.json").read_text())["map"]
    # ...and for its old east and south edge strips, frayed (0.25): trees and grass only.
    frayed = fray(g, old, meta)
    for y in range(OLD):
        for x in range(OLD):
            if g[y][x] != old[y][x]:
                assert ((x, y) in joined and g[y][x] in "#=") or ((x, y) in frayed and old[y][x] in "T.,b" and g[y][x] in "T.,"), \
                    f"the old region changed at {(x, y)}: '{old[y][x]}' -> '{g[y][x]}'"
    if out.exists():
        was = out.read_text().splitlines()
        for y in range(OLD):
            for x in range(OLD):
                assert was[y][x] == g[y][x] or (x, y) in joined or (x, y) in frayed, f"{(x, y)} of the old region differs from the committed terrain.txt"
    check(g, meta)
    OUT.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join("".join(r) for r in g) + "\n")
    counts = {}
    for r in g:
        for c in r:
            counts[c] = counts.get(c, 0) + 1
    print("wrote", out.relative_to(ROOT) if out.is_relative_to(ROOT) else out, dict(sorted(counts.items())))
    print("gates", GATES)


if __name__ == "__main__":
    main()
