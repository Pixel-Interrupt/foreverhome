"""0.70: wild and feral beasts sleep (easier prey asleep), herds huddle, flee or stand, and wolves
choose their prey, in the bubble, the hourly tier and the day step (game/tools/check_wild070.gd)."""
from conftest import tool


def test_wild070():
    code, out = tool("check_wild070", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
