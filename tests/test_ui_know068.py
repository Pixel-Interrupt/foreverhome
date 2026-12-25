"""0.68: knowing how on the real screen, headless (game/tools/ui_know068_check.gd): Craft folds a
recipe not known under "Don't know how yet", greyed, its line saying how it's learned, and the
default club stays ready; Build folds an unknown building the same way; Recipes marks what isn't
known; Talk folds a friend's recipes under "Ask how to make"; Help says what knowing is."""
from conftest import godot


def test_ui_know068(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_know068_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
