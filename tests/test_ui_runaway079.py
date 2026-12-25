"""0.79, the runaway clock (game/tools/ui_runaway079_check.gd): with the phone's touch guard on, a
thumb on the pad holds the clock only while a finger is down; the pad hidden under the thumb, a lift
only the screen saw, a lift nobody saw and a clock held by nothing each stop time (the last two with
a RUNAWAY line); a tile laid as you walk left finishing stops after a few seconds, still owed; the
Wait toggle runs on untouched."""
from conftest import godot


def test_ui_runaway079(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_runaway079_check.gd", "--",
                      "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
