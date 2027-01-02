"""1.7 (village_stutter, what_not_to_simulate): what was worked out for every village in one instant is done a
village a minute, or every few days, none of it left out or done twice, and the day log's lines made in pieces
are the lines made at once (game/tools/check_spread170.gd)."""
from conftest import tool


def test_spread170():
    code, out = tool("check_spread170", timeout=1800)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
