"""1.3's looks the designer picked from mockups: the smelter is the bloomery (game/tools/check_looks130.gd)."""
from conftest import tool


def test_looks130():
    code, out = tool("check_looks130", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
