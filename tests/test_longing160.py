"""1.6: what people want for themselves moves them, as many gather as the gap calls for, and the proof of both
(game/tools/check_longing160.gd, game/tools/census_unhappy160.gd, scripts/world_report.py's "happens")."""
import json
import re

from conftest import ROOT, tool
from test_report131 import EXPECT, _doc, world_report


def test_longing160():
    code, out = tool("check_longing160", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


def _seek(sk, sw, live=1):
    return {"v": 1, "w": 1, "d": 3, "s": 1, "p": "seek", "live": live, "sk": sk, "sw": sw}


def test_a_way_said_to_be_used_and_never_used_is_red():
    e = {"title": "t", "least": 100, "name_most": 3, "sources": {
        "purpose.goal_craft": {"in": ["live", "skip"], "by": "the craft they live for"},
        "belonging.company": {"in": ["live"], "by": "company"}}}

    def v(*lines):
        return world_report.happens(world_report.Facts(_doc(list(lines))), e)

    assert v()[0] == "AMBER"
    assert v(_seek({"purpose": [9, 1, 1]}, {}))[0] == "AMBER"   # too few to judge
    red, why = v(_seek({"purpose": [200, 40, 10]}, {"purpose.best_trade": 40}, live=0))
    assert red == "RED" and "the craft they live for" in why, why
    # company can't be seen in a skipped year, so a skipped year alone never judges it
    skipped = _seek({"purpose": [200, 40, 10], "belonging": [500, 0, 0]}, {"purpose.goal_craft": 40}, live=0)
    assert v(skipped)[0] == "GREEN"
    assert v(skipped, _seek({"belonging": [500, 0, 0]}, {}))[0] == "RED"
    table = "\n".join(world_report.happens_list(_doc([skipped])))
    assert "| purpose | 200 | 40 (20%) | 10 (25%) | goal_craft 40 |" in table, table


def test_a_way_seldom_called_for_is_judged_only_on_a_longer_world():
    """A source's own `least` is people-days short of its need before silence is a fault; never let off for good, and
    always with a note saying why."""
    e = {"title": "t", "least": 100, "name_most": 3, "sources": {
        "comfort.new_dish": {"in": ["live", "skip"], "by": "a new dish"},
        "comfort.own_clothes": {"in": ["live", "skip"], "by": "better clothes", "least": 1000, "note": "why"}}}

    def v(short):
        return world_report.happens(world_report.Facts(_doc([_seek({"comfort": [short, 5, 1]}, {"comfort.new_dish": 5})])), e)

    assert v(900)[0] == "GREEN"
    assert v(1100)[0] == "RED" and "better clothes" in v(1100)[1]
    for k, x in EXPECT["happens"]["sources"].items():
        assert x.get("least", EXPECT["happens"]["least"]) >= EXPECT["happens"]["least"], k
        assert "least" not in x or x.get("note"), k


def test_every_source_in_the_table_is_expected_by_the_report():
    """A source added to systems/longing.gd says so in scripts/expectations.json `happens`, and the other way about."""
    src = (ROOT / "game" / "sim" / "systems" / "longing.gd").read_text()
    table = src[src.index("const SOURCES := ["):]
    table = table[:table.index("\n]")]
    rows = {"%s.%s" % (n, i) for i, n in re.findall(r'"id": "(\w+)", "need": "(\w+)"', table)}
    told = set(EXPECT["happens"]["sources"])
    heart = {"purpose", "esteem", "comfort", "belonging", "safety"}
    assert rows == {k for k in told if k.split(".")[0] in heart}


def test_the_unhappy_village_tool_runs():
    code, out = tool("census_unhappy160", "--seed", "5", "--days", "12", "--sour", timeout=900)
    assert code == 0 and "SCRIPT ERROR" not in out, out
    assert re.search(r"UNHAPPY 12 days .* bad spells", out, re.S) and "(soured)" in out, out


def test_nothing_here_draws_from_the_worlds_dice():
    for f in ["longing", "hands"]:
        code = re.sub(r"#.*", "", (ROOT / "game" / "sim" / "systems" / (f + ".gd")).read_text())
        assert ".rng" not in code and "randf" not in code and "randi" not in code, f
    assert json.dumps(EXPECT["happens"])
