"""0.95 on the screen (game/tools/ui_life095_check.gd): the credits' closing poem in two columns, lit
as it is read, one attribution; the chore board's "I'll see to it" and "Give it up"; Build's wooden
and stone gates; the Do sheet's Craft rows the same with its memo on and off. Under xvfb-run where
installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_life095(tmp_path):
    args = ["--script", "res://tools/ui_life095_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--no-title"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
