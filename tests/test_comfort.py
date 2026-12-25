"""Comfort: expectations by prosperity, and feasts (0.39) (game/tools/check_comfort.gd)."""
from conftest import tool


def test_comfort():
    code, out = tool("check_comfort", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
