"""0.80 on the real screen (game/tools/ui_march080_check.gd): orders to a band sent to help, on Talk
with one of them and on Menu → Your band (Follow me, Defend, Go home; the order in force lit), a tap
giving the order, Go home ending their stay, and Help's words. Under xvfb-run where installed, else
headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_march080(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_march080_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_march080_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
