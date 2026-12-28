"""1.3 notes (game/tools/check_notes130.gd): thornwalls from bushes and stopped by a turn of the pad,
fish traps set into the water, a companion's own food packed for a trip, children clear of a fire, a
stand-in that sends no war party, the wizard's camp in the woods, the forge's two burns, an omen that
says why, more teachers, and razing as a raiding band's order."""
from conftest import tool


def test_notes130():
    code, out = tool("check_notes130", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
