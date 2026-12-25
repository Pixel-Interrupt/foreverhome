"""0.80: a band's loose marching order and orders to those sent to help (game/tools/check_march080.gd,
sim/systems/march.gd, sim/systems/defend.gd). A band on the move (an NPC's on its road, the player's on
the pad, a band's raiders coming in) keeps each to a tile of their own, hand to hand ahead of the
shooters, and goes into the fight's formation when it starts; waiting, they spread round the spot.
Fighters sent to help take Follow me / Defend / Go home from the player and from an NPC head; Go home
ends their stay without a broken word; a save mid-march goes on exactly."""
from conftest import tool


def test_march080():
    code, out = tool("check_march080", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out
