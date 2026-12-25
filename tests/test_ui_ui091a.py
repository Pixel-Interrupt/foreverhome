"""0.91, the designer's UI pass (first half), on the real screen (game/tools/ui_ui091a_check.gd): folds
blue for a group and red for what can't be done, red ones at the foot; no greyed row in the open;
a picture on every action row; Menu the bars alone at Zoom's size, Zoom's + and -, the pad's
buttons centred, Pack & Storage; the bell lit while something is unread; the Settings page and the
name in green; a band's verbs; the ember orange. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_ui091a(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_ui091a_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_ui091a_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
