"""1.2 bands: the sumpter pack, provisions for every band, and a band's end never unseen
(game/tools/check_bands120.gd)."""
from conftest import tool


def test_bands120():
    code, out = tool("check_bands120", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
