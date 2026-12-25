"""0.53: the player's answers on the 0.52 training buildings and exodus (game/tools/check_tune053.gd):
every guard on a watch's rota drills harder, in the bubble and the day step; a training yard (melee)
or the butts (ranged) musters a village's defence in a clash, continuously; far traders sell the
longbow; founders camp and build their first hut, and a founding that fails goes back to empty; one
adult alone may found a village; the world's ceiling slows births and arrivals in every tier."""
from conftest import ROOT, tool


def test_tune053():
    code, out = tool("check_tune053", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
