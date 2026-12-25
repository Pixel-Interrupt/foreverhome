"""Companions (0.31): a stray won over by food (game/tools/check_companion.gd)."""
from conftest import tool


def test_companion():
    code, out = tool("check_companion", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
