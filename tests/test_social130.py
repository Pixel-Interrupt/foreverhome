"""1.3: Social makes finding things out work better (game/tools/check_social130.gd)."""
from conftest import tool


def test_social130():
    code, out = tool("check_social130", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
