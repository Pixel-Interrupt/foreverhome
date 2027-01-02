"""1.7: the tutorial dream after the designer's new-player test (game/tools/check_dream170.gd)."""
from conftest import tool


def test_dream170():
    code, out = tool("check_dream170", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
