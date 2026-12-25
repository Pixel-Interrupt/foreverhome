"""0.79: raiders walk in (game/tools/check_raid079.gd). An abstract hour's step from outside the
player's bubble stops at its edge (Tiers.toward / edge / arrive), a band's raid travels as one party
at the slowest one's pace and comes in together, and the household is told once a raid
(`raiders_near`); a save mid-approach goes on the same, and steps that never come near are the plain
road. On the base build the four raiders were promoted 3 tiles from the store at minutes 71, 78, 85
and 92 (their own minutes of the hour), with no warning."""
from conftest import tool


def test_raid079():
    code, out = tool("check_raid079", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out
