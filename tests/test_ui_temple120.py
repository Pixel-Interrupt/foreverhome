"""1.2 (shrine_art): the god's temple drawn anew in the village's own manner: the picked look of
TileArt.TEMPLE_LOOKS on the map, every option 3x3 with its rise, no pale marble, warm, gilt, a wooden
door in the middle, its own snow in winter; a temple set down by the player drawn so, summer and
winter (game/tools/ui_temple120_check.gd). Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_temple120(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_temple120_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world", "--no-title"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_temple120_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", "--no-title", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
