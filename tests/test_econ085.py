"""0.85: the world's economy: villages' own traders (sim/systems/rounds.gd) sell plenty to the short,
buy with coin, barter goods for goods, walk there and back, settle at once in the day step or when
late, leave the player's home alone; far traders' coin is their place's purse and a far place that
stands for a built village carries that village's goods (game/tools/check_econ085.gd)."""
from conftest import tool


def test_econ085():
    code, out = tool("check_econ085", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
