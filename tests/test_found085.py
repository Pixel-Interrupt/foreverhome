"""0.85: founding together with a band beside you (the head chosen by standing, the offer passing on
after a "Not yet"), heads stepping down, and bands' ground (game/tools/check_found085.gd)."""
from conftest import tool


def test_found085():
    code, out = tool("check_found085", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
