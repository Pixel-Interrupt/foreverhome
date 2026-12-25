"""0.43, village life: Bree's take-and-return loop and the general guard, sleep cycles,
Keep only for food going off, no fields in deep winter, eating from the store first
(game/tools/check_life043.gd)."""
from conftest import tool


def test_life043():
    code, out = tool("check_life043", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
