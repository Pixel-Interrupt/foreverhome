"""1.1 (playtest): a founding begun while a frozen land caught up isn't given up at the first
midnight home: its give-up clock jumps with the world's over the untold days
(game/tools/check_catchup110.gd)."""
from conftest import tool


def test_catchup110():
    code, out = tool("check_catchup110", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
