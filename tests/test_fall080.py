"""0.80: a collapse in a fight drops you on the spot, and the default stance stops casting short of
it (game/tools/check_fall080.gd). A collapsed player or villager takes no further turn (no blow, cast
or step), stays asleep through the fight (not woken by it), is still struck by foes and covered by a
friend; the player's own cast and attack are refused. The default stance (no card) stops its wards,
unweaves and bolts at Magic.DEFAULT_GUARD and falls back to the bow; a villager stops higher still; a
card of the player's own keeps its own guard. The fight screen's warning words."""
from conftest import GAME, tool


def test_fall080():
    code, out = tool("check_fall080", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_a_sleeper_in_a_fight_takes_no_turn():
    """The root: Combat.tick gives someone asleep in a fight the down round, never a person's round."""
    src = (GAME / "sim" / "systems" / "combat.gd").read_text()
    assert 'elif e.action != null and e.action.type == "sleep":\n\t\t_down_round(world, defs, e)' in src
