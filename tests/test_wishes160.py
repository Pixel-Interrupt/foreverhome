"""1.6: what people go after for comfort, for esteem, and for the life they are living for, where the work was there
and nothing sent them to it (game/sim/systems/wishes.gd, game/tools/check_wishes160.gd, game/tools/census_wishes160.gd)."""
import json
import re

from conftest import ROOT, tool

SIM = ROOT / "game" / "sim" / "systems"


def test_wishes160():
    code, out = tool("check_wishes160", timeout=2400)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out


def test_nothing_here_draws_from_the_worlds_dice():
    code = re.sub(r"#.*", "", (SIM / "wishes.gd").read_text())
    assert ".rng" not in code and "randf" not in code and "randi" not in code


def test_every_row_names_what_is_there():
    """A row of Longing.SOURCES that looks to wishes.gd names functions wishes.gd has."""
    table = (SIM / "longing.gd").read_text()
    table = table[table.index("const SOURCES := ["):]
    rows = [r for r in table[:table.index("\n]")].splitlines() if "WISHES" in r]
    has = set(re.findall(r"^static func (\w+)", (SIM / "wishes.gd").read_text(), re.M))
    named = {n for r in rows for n in re.findall(r'"(?:find|day|still|after)": "(\w+)"', r)}
    assert len(rows) >= 8 and named <= has, named - has


def test_the_census_runs():
    code, out = tool("census_wishes160", "5", "4", "0", "off", timeout=600)
    assert code == 0 and "SCRIPT ERROR" not in out, out
    line = json.loads(next(x for x in out.splitlines() if x.startswith("WISH "))[5:])
    assert line["mode"] == "off" and not [k for k in line["who"] if k in ("comfort.paths", "comfort.other_food")], line
