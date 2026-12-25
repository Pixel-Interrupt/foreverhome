"""Taming an animal nobody keeps (0.38 playtest) (game/tools/check_tame.gd)."""
from conftest import tool


def test_tame():
    code, out = tool("check_tame", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
