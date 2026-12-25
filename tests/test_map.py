"""The land grows (Slice 7, piece E): the old region byte-identical, everything reachable,
the gates, Eastmere in a fresh world and gained exactly once by an older one
(game/tools/check_map.gd); and the generator still draws the committed terrain.txt."""
import hashlib
import importlib.util
import json

from conftest import GAME, ROOT, tool

MAP = GAME / "data" / "maps" / "slice_region"
OLD = 256
# The region as Vertical Slice 1 drew it (its 256 rows, a newline after each): what the
# generator's build_old() must still produce. Never update this.
OLD_SHA = "d5e7bfb415dcec7c0cfb7a57c5cf5bf0ddfc44df02b8a15c4d15322a00a57d0d"
# The same region as committed since 0.25: build_old() plus the two stretches of road that
# join it to the new land (make_slice_map.road(), 0.18) and its frayed east and south edge
# strips (make_slice_map.fray_plan(), 0.25: the player asked for the straight treeline to go).
# Each change to this is a decision of his, not a correction.
JOINED_SHA = "586ecde4b480c3b4865db4923ccf2d183f4afff113187dd3fe225f0b28ebba88"


def test_map():
    code, out = tool("check_map", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 14, out


def _gen():
    spec = importlib.util.spec_from_file_location("make_slice_map", ROOT / "scripts" / "make_slice_map.py")
    gen = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gen)
    return gen


def test_the_old_region_is_byte_identical():
    rows = (MAP / "terrain.txt").read_text().splitlines()
    assert len(rows) == 320 and {len(r) for r in rows} == {384}
    old = "".join(r[:OLD] + "\n" for r in rows[:OLD])
    assert hashlib.sha256(old.encode()).hexdigest() == JOINED_SHA
    drawn = "".join("".join(r) + "\n" for r in _gen().build_old())
    assert hashlib.sha256(drawn.encode()).hexdigest() == OLD_SHA


def test_only_the_roads_and_the_frayed_edge_changed_the_old_region():
    gen = _gen()
    old = gen.build_old()
    rows = (MAP / "terrain.txt").read_text().splitlines()
    meta = json.loads((MAP / "map.json").read_text())["map"]
    road = set(gen.road())
    frayed = gen.fray_plan(old, meta)
    changed = {(x, y) for y in range(OLD) for x in range(OLD) if rows[y][x] != old[y][x]}
    assert changed and changed <= road | set(frayed)
    assert all(rows[y][x] in "#=" for x, y in road)
    assert all(old[y][x] in ".,Tb^r~#=" for x, y in road)  # ground, wood or water: never a green or an outcrop
    assert len(road) < 250
    # The fraying turns trees to grass and grass to trees, nothing else, only near the old
    # east and south edges, and never inside a place.
    for (x, y), c in frayed.items():
        assert old[y][x] in "T.,b" and c in "T.," and min(OLD - 1 - x, OLD - 1 - y) < gen.FRAY_BAND
        for pl in meta["places"]:
            ax, ay, aw, ah = pl["area"]
            assert not (ax <= x < ax + aw and ay <= y < ay + ah), f"{(x, y)} is inside {pl['id']}"
    assert 500 < len(frayed) < 6000


def test_the_generator_draws_the_committed_map():
    gen = _gen()
    old = gen.build_old()
    g = gen.grow(old)
    gen.join(g)
    meta = json.loads((MAP / "map.json").read_text())["map"]
    gen.fray(g, old, meta)
    rows = (MAP / "terrain.txt").read_text().splitlines()
    assert ["".join(r) for r in g] == rows
    gen.check(g, meta)  # structures on ground, everything reachable, the gates where map.json says
    assert {g_["id"]: tuple(g_["pos"]) for g_ in meta["gates"]} == gen.GATES
