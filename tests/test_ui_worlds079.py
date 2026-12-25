"""0.79 on the real screen (game/tools/ui_worlds079_check.gd): the land map with the world above it,
pushing off the edge (asked, the loading screen, the next map), Leave band and its warning, coming
back to the away card, and the new world's map and village picks. Under xvfb-run where installed,
else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_worlds079(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_worlds079_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_worlds079_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
