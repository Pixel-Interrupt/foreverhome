"""Favours and gifts (0.16): what someone needs handed over for nothing, made things given,
the warmth each earns and how it wears thin (game/tools/check_kindness.gd)."""
from conftest import tool


def test_kindness():
    code, out = tool("check_kindness", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
