"""Raids and rumour (Slice 4): word of empty stores, hungry neighbours raiding the
homestead in the bubble, away, and in the day step (game/tools/check_raids.gd)."""
from conftest import tool


def test_raids():
    code, out = tool("check_raids", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
