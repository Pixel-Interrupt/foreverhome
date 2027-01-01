"""1.6 (game/tools/check_storm160.gd, systems/drench.gd `drives_in`): the timid go in from a storm at once, most once it would
chill them, and the tough when they are cold, whoever's people they are."""
from conftest import tool


def test_storm160():
    code, out = tool("check_storm160", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "FAIL" not in out and "PASS" in out, out
