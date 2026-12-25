"""Dark magic (Slice 6, piece K): the dark art as data, no dark casting without it, its price
in belonging, a dark cast draining the victim and not the caster, the victim's nameless
symptom, witnesses knowing (and a friendship ending), suspicion from patterns, a dark caster
in a break draining the nearest, the trusted-only lesson, the commands' refusals, and a world
with dark magic round-tripping (game/tools/check_dark.gd)."""
from conftest import ROOT, tool


def test_dark():
    code, out = tool("check_dark", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 15, out
