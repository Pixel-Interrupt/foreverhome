"""0.46 screens and names (game/tools/check_ui046.gd): the living each their own name, once,
on load; a dead field's own Clear row, and villagers clear them; the Talk sheet's regard bar
(no number on it, no "know them better"); chimneys that smoke; work from any household with
a want; a main menu with no Lately that fits the screen."""
from conftest import godot


def test_ui046(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/check_ui046.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
