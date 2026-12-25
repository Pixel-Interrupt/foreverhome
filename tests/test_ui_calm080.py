"""0.80 on the real screen (game/tools/ui_calm080_check.gd): a housemate's mood and what's weighing on it
on their Talk sheet (their sickness among it); in a bad spell a "Cast calm on" row that calms them, or
without the spell a word on how it's eased; the player's own Mood sheet lists their sickness; sick and
hurt, the body chip reads "HP n" with the sickness's word whole. Under xvfb-run where installed, else
headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_calm080(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_calm080_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_calm080_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
