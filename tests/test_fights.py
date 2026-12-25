"""Fights remembered (0.43) (game/tools/check_fights.gd)."""
from conftest import tool


def test_fights():
    code, out = tool("check_fights", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
