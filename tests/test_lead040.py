"""0.40, the lead's pieces: Keep's food cost, the travelling healer, housemates warming
(game/tools/check_lead040.gd)."""
from conftest import tool


def test_lead040():
    code, out = tool("check_lead040", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
