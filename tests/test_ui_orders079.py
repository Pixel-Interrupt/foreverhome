"""0.79 on the real screen (game/tools/ui_orders079_check.gd): the band orders' quick row while you
lead a band out (the order in force lit, gone in a fight), Camp from it, the orders on Menu → Your
band and Do → Here, and Help's words for them. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_orders079(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_orders079_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_orders079_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
