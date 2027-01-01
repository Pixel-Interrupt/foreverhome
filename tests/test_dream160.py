"""1.6: the tutorial dream's water and first hunt (game/tools/check_dream160.gd)."""
from conftest import tool


def test_dream160():
    code, out = tool("check_dream160", timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
