"""0.60 skill in the gathering (game/tools/check_yield060.gd): a gathering's round follows a
logistic curve of the gatherer's raw level (a beginner well under half, a master three times
and more), the same in every tier; crafts, harvests and the animals keep the old line; villagers
rank their foods by their own hand; the day step's land supply counts rounds; a snarer's pelt
comes only with skill."""
import json

from conftest import GAME, tool


def test_yield060():
    code, out = tool("check_yield060", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out


def test_yield060_data():
    world = json.loads((GAME / "data" / "config" / "world.json").read_text())
    curves = world["skills"]["curves"]
    assert set(curves) >= {"foraging", "hunting", "construction", "smithing", "forestry", "mining", "fishing"}
    for sk, c in curves.items():
        assert 0 < c["least"] < 1 < c["most"], sk
        assert 0 < c["mid"] < world["skills"]["max_level"] and c["width"] > 0, sk
    procs = {}
    for f in (GAME / "data" / "processes").glob("*.json"):
        for d in json.loads(f.read_text())["processes"]:
            procs[d["id"]] = d
    assert procs["cut_thatch"]["skill"] == "foraging", "thatch is gathered (1.6)"
    pelt = [f for f in procs["hunt_small_game"].get("finds", []) if f["item"] == "rabbit_pelt"]
    assert len(pelt) == 1 and pelt[0]["share"] == 1.0 and 0.4 <= pelt[0]["chance"] <= 0.5 and "by_level" in pelt[0]
    assert procs["stitch_pelts"]["outputs"][0]["item"] == "hide"
