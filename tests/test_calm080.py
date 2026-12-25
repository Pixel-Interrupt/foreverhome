"""0.80: a calming eases someone in a bad spell (game/tools/check_calm080.gd, Magic.calm_person):
+CALM_PERSON_MOOD for the spell's hours, and the break ends once food, water and warmth are met;
not the caster, not a hostile, not out of reach; the calming's sentence names who was eased."""
from conftest import tool


def test_calm080():
    code, out = tool("check_calm080", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 4, out
