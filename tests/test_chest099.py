"""Personal chests (0.99, ask `personal_chest`): indoors only, its maker's, never the household's
store; only its holder opens it; broken open (heard) or carried off (heavy) by the player and by
villagers alike; passed on at death; villagers make, fill, and dress from theirs; saves
(game/tools/check_chest099.gd)."""
from conftest import tool


def test_chest099():
    code, out = tool("check_chest099", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
