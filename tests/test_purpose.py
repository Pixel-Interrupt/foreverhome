"""Purpose: life goals (0.31+) (game/tools/check_purpose.gd)."""
from conftest import tool


def test_purpose():
    code, out = tool("check_purpose", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
