"""1.5: pasture in pens (game/tools/check_pasture150.gd): whole numbers with the old balance, better
ground that gives more, a household's leaning to it, the marks, and the words. And on the real screen
(game/tools/ui_pasture150_check.gd): the mark in the middle of a pen, read only when something changed,
and the pen's sheet. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot, tool


def test_pasture150():
    code, out = tool("check_pasture150", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_pasture150_screen(tmp_path):
    args = ["--script", "res://tools/ui_pasture150_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--world-seed", "7", "--no-title"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
