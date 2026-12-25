"""0.57: fights nobody landed a blow in written down (the player's wolves), the shield only in a free
hand, no raw meat eaten (cooked at home, at a band's camp), barley counted once, writing burned,
"what's new" counting what asking brings, a band's camp pointed at, a round's length following the
pace, crafts made at the workshop (game/tools/check_life057.gd)."""
from conftest import tool


def test_life057():
    code, out = tool("check_life057", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
