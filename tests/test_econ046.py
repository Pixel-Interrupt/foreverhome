"""0.46 after the years: seed kept to a reserve and fields by mouths and hands; food that
won't keep gathered only as home can use it, and the day step spoiling at the day's warmth;
plans built in the skip, a stuck one waiting, and thanks for finishing one; threat that grows
with the home (game/tools/check_econ046.gd)."""
from conftest import tool


def test_econ046():
    code, out = tool("check_econ046", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
