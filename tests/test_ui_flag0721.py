"""The flags of what the player said yes to (game/tools/ui_flag0721_check.gd): a hand with someone's
plan accepted from its sheet puts a pennant with what and for whom on the minimap and the big map;
kept, lapsed or broken it comes down; an ask answered "I'll come" flags the one in need, with an
arrow at the screen's edge while out of sight, and comes down when released; the other words given
each have their flag; the player's own flag is never touched and no asked flag is saved. Under
xvfb-run at the phone's size where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_flag0721(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_flag0721_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_flag0721_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
