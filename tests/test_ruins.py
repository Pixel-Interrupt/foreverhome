"""Ruins (0.34) (game/tools/check_ruins.gd)."""
from conftest import tool


def test_ruins():
    code, out = tool("check_ruins", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
