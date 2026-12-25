"""0.45, people: no flicker at the bubble's edge, villagers' looks by id, friends call at
home and within reach, a far trader is quiet news (game/tools/check_people045.gd)."""
from conftest import tool


def test_people045():
    code, out = tool("check_people045", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
