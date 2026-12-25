"""0.68.1: the designer's fixes (game/tools/check_fix0681.gd, ui_fix0681_check.gd): armour (a jerkin,
a hide cloak) kept in the armoury first whatever its warmth; villagers put armour on when a band is
expected or a fight starts and warm clothes back on after, the player never made to; taking apart
goes through a whole stack; in the Arena a stance changed takes up its weapon, the armoury's arms
are drawn for the match (copies only) and each person's blow by blow is on their sheet; rest's
trend arrow is solid (0.83.3: food's and water's too, they always fall)."""
from conftest import godot, tool


def test_fix0681():
    code, out = tool("check_fix0681", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_fix0681_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fix0681_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_fix0681_markup():
    from conftest import ROOT
    game = ROOT / "game"
    assert 'const TREND_STEADY := ["rest", "food", "water"]' in (game / "view" / "main.gd").read_text()
    assert "Lazy.l(\"res://sim/systems/clothes.gd\").armed_hour(world, defs)" in (game / "sim" / "systems" / "strike.gd").read_text()
