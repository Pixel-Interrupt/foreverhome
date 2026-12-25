"""Laying food by (0.28): the drying recipes, a villager's job at the rack live, by the hour
and in the day step, and the racks older worlds gain (game/tools/check_preserve.gd)."""
from conftest import ROOT, tool


def test_preserve():
    code, out = tool("check_preserve", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
