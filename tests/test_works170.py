"""1.7 (fine_shields, made_quarry_on_stone, pit_by_quarry, quarry_in_influence): shields carry a grade that protects
better, and a quarry works does good at a made world's start, beside a pit, and anywhere in a village's influence
(game/tools/check_works170.gd)."""
from conftest import tool


def test_works170():
    code, out = tool("check_works170", timeout=1800)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
