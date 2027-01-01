"""1.6 (game/tools/check_indoors160.gd, systems/indoors.gd): people idle in the same building talk, or the one who knows
more teaches the other, once a day each; not through walls, nor with an enemy, nor somebody at work; by the hour alike;
the same after a save; and a made world left alone for two winter days is livelier indoors than before."""
from conftest import tool


def test_indoors160():
    code, out = tool("check_indoors160", timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
