"""1.0.2 (dog_aboard): a companion comes aboard any boat in its keeper's lap (no seat of its own),
is carried with them, steps off with them, eats from a longship's hold when hungry, rides through a
reload, and crosses the map's edge aboard (game/tools/check_lap102.gd)."""
from conftest import tool


def test_lap102():
    code, out = tool("check_lap102", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
