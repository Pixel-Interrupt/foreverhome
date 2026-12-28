"""1.3 (handaxe): a one-handed axe, a weapon first, that fells slowly and badly
(game/tools/check_handaxe130.gd)."""
from conftest import godot


def test_handaxe130():
    code, out = godot("--script", "res://tools/check_handaxe130.gd", timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
