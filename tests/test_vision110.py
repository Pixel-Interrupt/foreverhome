"""1.1 (the designer's notes on the vision mockups): the singing grove by night at its cairn,
Stonebarrow's watchtower bottom left, Barleyford's hens penned up top, and the overdue tend drop
blue (game/tools/check_vision110.gd)."""
from conftest import tool


def test_vision110():
    code, out = tool("check_vision110", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
