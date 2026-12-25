"""0.66, the Arena release's combat rules (game/tools/check_combat066.gd): the slower cadence,
Combat.tune's two knobs, a boar's fast charge, palisades as cover (shots miss more, no blow
across, raiders go round, archers take their places), armour's weight on the pace, fights
written down while the player sleeps, the idle shield beside a two-handed weapon, and magic with
a bow never both in a round."""
from conftest import tool, GAME


def test_combat066():
    code, out = tool("check_combat066", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out

def test_the_equipped_shield_is_the_one_in_hand():
    # The Pack's Equipped fold (the top of the sheet) shows the shield only while a hand is free
    # for it: the same Arms.shield_held the armour and its weight are taken with.
    src = (GAME / "view" / "main.gd").read_text()
    body = src[src.index("func _equipped(pc)"):src.index("static func _piece_key")]
    assert "Arms.shield_held(defs, pc, Combat.effective_method(world, defs, pc))" in body
    assert "Arms.shield(defs, pc)" not in body

def test_help_says_how_fights_go_now():
    src = (GAME / "view" / "help.gd").read_text()
    for words in ["A palisade is cover", "Armour weighs on you", "a shot or a bolt more slowly"]:
        assert words in src, words
