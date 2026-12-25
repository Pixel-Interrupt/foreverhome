"""0.84 (lands) on the real screen (game/tools/ui_lands084_check.gd): the crossing screen shows ansimuz's
landscapes (one picture, credited, panned and crossfaded into the next, let go when done, nothing past
the edge; the next crossing begins with another), and on the new land the book still holds the first
land's finds, its land map is blank, and Obituaries, Fights and History list the first land's entries
with its name. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_lands084(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_lands084_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_lands084_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
