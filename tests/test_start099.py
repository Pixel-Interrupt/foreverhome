"""0.99 (game/tools/check_start099.gd): apprenticeships (any skill a new character has none of, or the
hollow art: level 1, a first use, word of a master as news, the title; the art drops their god; once
only; the dream carries nothing back; children coming of age take one by their leanings; a reload
goes on the same), Sing with the tree (the oak's own game, its line rising up the trunk, played well
and badly), and a stance card's own picture (kept with the card; rows that fell to the spade)."""
from conftest import GAME, tool


def test_start099():
    code, out = tool("check_start099", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out


def test_start099_wiring():
    main = (GAME / "view" / "main.gd").read_text()
    assert main.count("Apprentice.mark_due(") == 3   # Begin, a new character here, a new land
    assert "func _after_dream()" in main and "_appr_due_check" in main
    dream = (GAME / "view" / "dream_view.gd").read_text()
    assert dream.count("m._after_dream") >= 3   # woken, "No, wake now", and no dream to offer
    assert '"res://sim/systems/apprentice.gd"' in (GAME / "sim" / "core" / "lazy.gd").read_text()
    for f in ["children.gd", "chronicle.gd"]:
        assert 'apprentice.gd").come_of_age(world, defs, e)' in (GAME / "sim" / "systems" / f).read_text(), f
