"""1.3's newcomer fixes on the screen (game/tools/ui_newcomer130_check.gd): magic's price on the Experiment
row and in the learning notice, far villages' doings folded and your own news first, Chat near the top of
Talk, the › arrows after a redraw, the last fight cleared, a free name suggested, Sleep until morning, the
Wait button's word, and the home banner's shapes. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_newcomer130_ui(tmp_path):
    args = ["--script", "res://tools/ui_newcomer130_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
