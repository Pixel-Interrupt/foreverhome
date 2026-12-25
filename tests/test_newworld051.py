"""0.51: a new world: the flow on a first install and after a wipe, and World.found's
player options (game/tools/check_newworld051.gd, ui_newworld051_check.gd)."""
from conftest import godot, tool


def test_newworld051():
    code, out = tool("check_newworld051", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_newworld051_on_the_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_newworld051_check.gd", "--",
                      "--world-dir", str(tmp_path), "--new-world", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
    # The world it began is on disk: the next start opens it, with no flow.
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_newworld051_check.gd", "--",
                      "--world-dir", str(tmp_path), "--new-world", "--expect-world", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
