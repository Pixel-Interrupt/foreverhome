"""Combat (Slice 3): Cairn blows, stances, morale, allies, injuries and treatment, animals
(spawning, hunting, drops, purging), the commands, a fight identical after a reload, and the
v8 -> v9 migration (game/tools/check_combat.gd)."""
from conftest import ROOT, tool


def test_combat():
    code, out = tool("check_combat", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 16, out
