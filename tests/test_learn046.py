"""0.46 learning (game/tools/check_learn046.gd): leanings from nature, learning by them, a
household's scarcity, lessons, gated skills and aims by want, spare hours to the focus."""
from conftest import tool


def test_learn046():
    code, out = tool("check_learn046", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
