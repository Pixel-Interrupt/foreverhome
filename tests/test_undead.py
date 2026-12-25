"""The undead (0.31+) (game/tools/check_undead.gd)."""
from conftest import tool


def test_undead():
    code, out = tool("check_undead", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
