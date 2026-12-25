"""0.97 on the screen (game/tools/ui_faith097_check.gd): Menu -> Faith lists every change to favour
(an answered prayer's cost, an offering's gain, the night's fade); waking after a night in which a
prayer was answered says how favour moved and why; the answered-prayer toast says its cost. Under
xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_faith097(tmp_path):
    args = ["--script", "res://tools/ui_faith097_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
