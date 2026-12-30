"""1.5: how long it is from village to village by the way there is, and what trade does with it
(game/tools/check_ways150.gd)."""
from conftest import tool


def test_ways_between_villages():
    code, out = tool("check_ways150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
