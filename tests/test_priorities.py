"""Household priorities (0.37) (game/tools/check_priorities.gd)."""
from conftest import tool


def test_priorities():
    code, out = tool("check_priorities", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
