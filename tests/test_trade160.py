"""1.6: when a village sends somebody to trade, what those who long to be rich do about it, and what people who don't feel
safe build (game/sim/systems/setting_out.gd, riches.gd, and wary.gd; game/tools/check_trade160.gd and census_trade160.gd)."""
import json
import re

from conftest import ROOT, tool

SIM = ROOT / "game" / "sim" / "systems"
FILES = ["setting_out", "riches", "wary"]


def test_trade160():
    code, out = tool("check_trade160", timeout=2400)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out


def test_nothing_here_draws_from_the_worlds_dice():
    for f in FILES:
        code = re.sub(r"#.*", "", (SIM / (f + ".gd")).read_text())
        assert ".rng" not in code and "randf" not in code and "randi" not in code and "_roll" not in code, f


def test_no_daily_chance_sends_a_round():
    code = re.sub(r"#.*", "", (SIM / "rounds.gd").read_text())
    day = code[code.index("static func _day("):code.index("static func _go(")]
    assert "_roll" not in day and "CHANCE" not in code


def test_every_row_names_what_is_there():
    """A row of Longing.SOURCES that looks to riches.gd or wary.gd names functions they have."""
    table = (SIM / "longing.gd").read_text()
    table = table[table.index("const SOURCES := ["):]
    table = table[:table.index("\n]")]
    for path, f in [("RICHES", "riches"), ("WARY", "wary")]:
        rows = [r for r in table.splitlines() if path in r]
        has = set(re.findall(r"^static func (\w+)", (SIM / (f + ".gd")).read_text(), re.M))
        named = {n for r in rows for n in re.findall(r'"(?:find|day|made)": "(\w+)"', r)}
        assert len(rows) >= 2 and named <= has, named - has


def test_the_census_runs():
    code, out = tool("census_trade160", "5", "4", "0", "off", timeout=600)
    assert code == 0 and "SCRIPT ERROR" not in out, out
    line = json.loads(next(x for x in out.splitlines() if x.startswith("TRADE "))[6:])
    assert line["mode"] == "off" and not [k for k in line["who"] if k in ("purpose.to_sell", "safety.walls", "safety.lights")], line
