"""1.3: the designer's later notes on 1.2.1, on the screen (game/tools/ui_equip130_check.gd): a good
belt or purse worn shows as itself (it was drawn plain and listed again under Carried), and Equip on a
second axe says why a place is taken, in sight, and lets another grade go in hand."""
from conftest import godot


def test_ui_equip130(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_equip130_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
