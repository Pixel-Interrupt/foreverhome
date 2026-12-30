"""0.50 the margin: the land feels its numbers (wild yields fall with harvesting pressure per
area, in every tier), lean and good years run together across the region, and a household
notices who pulls their weight (game/tools/check_margin050.gd)."""
from conftest import tool


def test_margin050():
    code, out = tool("check_margin050", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
