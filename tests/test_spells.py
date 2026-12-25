"""0.42 magic with a shape (game/tools/check_spells.gd): the tree (`requires_spells` gates
teaching, working out and reading), bolts paid in different needs (the hardest payable is
thrown; the player can name one), frost shard's chill, stone fist's reach, thunderbolt's double
price, Quicken, Calm and Far sight, villagers' use of them, natures choosing spells, sites'
own writing, scripted fights against a wolf and a band, round trips and older worlds."""
from conftest import ROOT, tool


def test_spells():
    code, out = tool("check_spells", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 18, out
