"""0.87 (view) on the real screen (game/tools/ui_view087_check.gd): the carved oak d-pad and its lit
arm turned onto the arm held, behaviour unchanged; the knight-in-the-hawk Stance picture on both
Stance buttons; the handcart's load in ink and its pace penalty in red; the long-press card as the
whole sheet; the placing prompt after the first tap only; a batch's tally in items made and inputs
left; the stone rod tied with rope and the Gaelic names. Under xvfb-run where installed, else
headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_view087(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_view087_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_view087_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
