"""Personality (0.41; game/tools/check_traits.gd)."""
from conftest import tool


def test_traits():
    code, out = tool("check_traits", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
