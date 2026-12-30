"""1.5 (report_loops): the day log and the world report find villagers who do and undo the same thing with
nothing done in between (game/tools/check_loops150.gd; scripts/world_report.py's `loops`)."""
import json
import sys

from conftest import ROOT, tool

sys.path.insert(0, str(ROOT / "scripts"))
import world_report  # noqa: E402

EXPECT = json.loads((ROOT / "scripts" / "expectations.json").read_text())


def _doc(lp):
    line = {"p": "a", "d": 1, "n": 4, "fd": 9, "rk": {"n": 60}, **({"lp": lp} if lp else {})}
    return {"villages": {"a": {"label": "Ashford"}}, "lines": [line]}


def test_the_day_log_sees_loops():
    code, out = tool("check_loops150", timeout=300)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out


def test_the_report_names_them():
    f = world_report.Facts(_doc(None))
    assert world_report.loops(f, EXPECT["loops"])[0] == "GREEN"
    v, why = world_report.loops(world_report.Facts(_doc({"Hale: spear": 4})), EXPECT["loops"])
    assert v == "AMBER" and "Hale of Ashford (spear), 4 times" in why
    assert world_report.loops(world_report.Facts(_doc({"Hale: iron_spear": 30})), EXPECT["loops"])[0] == "RED"
