"""0.99 on the screen (game/tools/ui_npe099_check.gd), from the designer's notes after trying a new
start: the new-world screen holds its buttons with a moving bar while the land is made; "Where in the
world" shows the lands and the start village in their own tiles; eye colours, more skin tones, and new
hair cuts are offered and drawn (the hollow still greys them); Settings can hide the player's helmet;
"What you live for" offers only each path's first step. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_npe099():
    args = ["--script", "res://tools/ui_npe099_check.gd"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
