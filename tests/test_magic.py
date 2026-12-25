"""Magic (Slice 4): the taught-gated skill, spells as lessons from a friend who knows them,
learn costs for good and cast costs at once, the four effects (a bolt at range, a glow,
mending, keeping), overcasting, the hermit, neighbours casting, the v9 -> v10 migration
and a world with spells round-tripping (game/tools/check_magic.gd). magic2: working a spell
out alone (the learn cost win or lose), knit (a set injury cured, borne by the healer), the
ward and the Protect + Magic cell, and older worlds' Maud learning the new spells."""
from conftest import ROOT, tool


def test_magic():
    code, out = tool("check_magic", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 29, out
