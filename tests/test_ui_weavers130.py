"""1.3 the weavers and the tower's maps on the screen (game/tools/ui_weavers130_check.gd): a hanging
hung and a map posted from Do, the tower's maps read, a dyed tunic on the figure, and Help. Under
xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_weavers130(tmp_path):
    args = ["--script", "res://tools/ui_weavers130_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
