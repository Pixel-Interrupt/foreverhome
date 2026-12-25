"""0.64 on the screen: an aura raised from the Magic tab, held on the status line and dropped;
Unweave never cast at will; the Stance sheet's unweaving switch; Help's deeper spells
(game/tools/ui_spell064_check.gd)."""
from conftest import godot


def test_ui_spell064(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_spell064_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
