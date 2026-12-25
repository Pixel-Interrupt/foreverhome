"""1.0 (lessons_half) on the screen (game/tools/ui_lesson100_check.gd): the practice game shows the
whole lesson's bar above the board, labelled with the games left; a lesson is half its old hours."""
from conftest import ROOT, godot


def test_ui_lesson100(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_lesson100_check.gd", "--",
                      "--world-dir", str(tmp_path), "--new-world", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out


def test_lesson100_markup():
    view = (ROOT / "game" / "view" / "minigames.gd").read_text()
    assert "func set_lesson(" in view and '"Lesson · %s"' in view
    sim = (ROOT / "game" / "sim" / "systems" / "requests.gd").read_text()
    assert "const LESSON_PACE := 2.0" in sim
