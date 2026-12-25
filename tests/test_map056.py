"""0.56, the bigger map: the hand-made map grown to 768 x 640 round its 384 x 320 block (the block
byte for byte, every old place, structure and person where it was; eight villages in the new
land, gained once by older worlds), maps made from a world's seed and kept in its save (format
15), the land's squares keyed for any width (older books migrated), feral herds as many as the
land holds (game/tools/check_map056.gd). With the player's world on this machine (`FH_PLAYTEST_WORLD`,
else build/logs/phone/world3.json under the repo or the worktree's checkout), every entity,
structure and bond of it is kept."""
import hashlib
import json
import os
from pathlib import Path

from conftest import GAME, ROOT, tool

MAP = GAME / "data" / "maps" / "grown_region"
SMALL = GAME / "data" / "maps" / "slice_region"
# The map as every world saved before 0.56 knows it: the 384 x 320 block (a newline after each
# row). Never update this.
BLOCK_055_SHA = "de9d03dd61e66a391ac1129ef6a166e5edba17cf4da2c9bd984419e7bf0221a6"


def _playtest():
    env = os.environ.get("FH_PLAYTEST_WORLD")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world3.json"
        if p.exists():
            return str(p)
    return ""


def test_map056():
    args = ["--fixtures", str(ROOT / "fixtures" / "saves")]
    if _playtest():
        args += ["--playtest", _playtest()]
    code, out = tool("check_map056", *args, timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out


def test_the_old_block_is_byte_identical():
    rows = (MAP / "terrain.txt").read_text().splitlines()
    assert len(rows) == 640 and {len(r) for r in rows} == {768}
    block = "".join(r[:384] + "\n" for r in rows[:320])
    assert hashlib.sha256(block.encode()).hexdigest() == BLOCK_055_SHA
    # the hand-made map itself is as it was (the tools and checks found their worlds on it)
    assert hashlib.sha256((SMALL / "terrain.txt").read_bytes()).hexdigest() == BLOCK_055_SHA


def test_older_worlds_move_to_the_grown_map():
    text = (GAME / "sim" / "save" / "migrate.gd").read_text()
    assert 'const GROWN_FROM := "slice_region"' in text and 'const GROWN_TO := "grown_region"' in text
    small = json.loads((SMALL / "map.json").read_text())["map"]
    grown = json.loads((MAP / "map.json").read_text())["map"]
    assert grown["id"] == "grown_region" and small["size"] == [384, 320]
    for k in ["structures", "places", "people", "bonds", "opinions", "stores", "livestock"]:
        assert grown[k][:len(small[k])] == small[k], k
    assert grown["spawn"] == small["spawn"] and grown["passers_by"] == small["passers_by"]


def test_what_the_old_map_gave_is_where_it_was():
    meta = json.loads((MAP / "map.json").read_text())["map"]
    grown = meta["grown"]
    assert grown["from"] == [384, 320]
    old_places = [p for p in meta["places"] if p["area"][0] < 384 and p["area"][1] < 320]
    assert [p["id"] for p in old_places] == ["homestead", "brackenford", "hermitage", "eastmere"]
    assert [p["id"] for p in meta["places"][:4]] == ["homestead", "brackenford", "hermitage", "eastmere"]
    assert len(meta["places"]) == 12
    assert meta["spawn"] == [50, 130]
    assert {g["id"]: g["pos"] for g in grown["gates"]} == {"east": [383, 123], "south": [44, 319]}
    gates = {g["id"]: g["pos"] for g in meta["gates"]}
    assert gates["east"][0] == 767 and gates["south"][1] == 639
    # nothing new inside the old block, nothing old outside it
    for s in meta["structures"][:36]:
        assert s["pos"][0] < 384 and s["pos"][1] < 320
    for s in meta["structures"][36:]:
        assert s["pos"][0] >= 384 or s["pos"][1] >= 320, s
    ids = [p["id"] for p in meta["people"]]
    assert ids[:8] == ["hale", "tamsin", "orrin", "bree", "maud", "wynn", "aldith", "corbin"]
    assert len(ids) == len(set(ids))
    names = [p["name"] for p in meta["people"]]
    assert len(names) == len(set(names))
    for n in names[8:]:
        assert n not in grown["avoid"]


def test_the_format_bump_has_its_fixture():
    d = json.loads((ROOT / "fixtures" / "saves" / "v15_made_map.json").read_text())
    assert d["format_version"] == 15
    made = d["map"]["made"]
    assert d["map"]["id"].startswith("made1_") and made["size"] == [768, 640]
    assert len(made["meta"]["places"]) == 12
