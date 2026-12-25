"""0.99: ruins hold written recipes; new lands' Oaksinging teachers may know the Glaive (game/tools/check_recipes099.gd)."""
from conftest import tool


def test_recipes099():
    code, out = tool("check_recipes099", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
