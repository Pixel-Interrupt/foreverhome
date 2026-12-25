"""0.58: caster weapons and two hands (game/tools/check_arms058.gd): staves and idols imbued to
cut one spell's price, made only from writing, breaking on use, imbued at the spell's own needs;
two-handed staves, bows, pike, greatsword and maul, no staff with a shield, the sling with one;
the stance leaning the choice for the player and villagers alike; a magic stance shooting its bow
at a foe past the bolt's reach (the player's raid, world6, when it is on the machine)."""
from conftest import tool


def test_arms058():
    code, out = tool("check_arms058", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
