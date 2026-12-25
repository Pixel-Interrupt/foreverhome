"""0.95 on the screen (game/tools/ui_combat095_check.gd): "Parried", "Riposte", and "Blocked" float
over the fighters and the lines say so; a shield cracked by a shot is a red toast; Do's gathering row
carries a red Bare chip for a follower of the Green on ground worked bare (not for another god's);
the Anvil's warning is toasted. Under xvfb-run where installed, else headless (on a made map)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_combat095(tmp_path):
    args = ["--script", "res://tools/ui_combat095_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--made-map"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
