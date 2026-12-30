"""1.5 (cascading_trade): a village with more of something than it needs trades it on to one that lacks it,
which does the same in its turn (game/tools/check_cascade150.gd)."""
from conftest import tool


def test_surplus_passes_from_village_to_village():
    code, out = tool("check_cascade150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
