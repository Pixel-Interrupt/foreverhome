"""0.72.1: milk laid by in time, and a lone raw meat cooked (game/tools/check_milk0721.gd): butter
is a laying-by recipe with no station; a household keeps back what it will drink and lays by the
rest, the spare going off first; milk going off in a pack goes home; with a long building job at
home, the milk is still made into cheese and little rots, in the bubble, the hourly tier and the
day step; a home without a rack churns butter; one raw meat or fish is cooked."""
from conftest import tool


def test_milk0721():
    code, out = tool("check_milk0721", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
