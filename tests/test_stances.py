"""Villagers' stances (0.41; game/tools/check_stances.gd)."""
from conftest import tool


def test_stances():
    code, out = tool("check_stances", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
