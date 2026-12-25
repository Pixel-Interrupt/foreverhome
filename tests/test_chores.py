"""The chore board on a hut (0.38 playtest; game/tools/check_chores.gd)."""
from conftest import tool


def test_chores():
    code, out = tool("check_chores", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
