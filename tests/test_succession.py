"""Succession (Slice 2): heirs by their home bond's age, taking over after the player
character's death, the world going on, the lineage (game/tools/check_succession.gd)."""
from conftest import ROOT, tool


def test_succession():
    code, out = tool("check_succession", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out


def test_new_playthroughs():
    code, out = tool("check_newcomer", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
