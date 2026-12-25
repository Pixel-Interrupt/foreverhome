"""1.0 (climate_rows) on the screen (game/tools/ui_climate100_check.gd): the new-world screen's world
is five rows deep, each row drawn by its climate (the middle sun-baked), the temperate rows marked with
a leaf as the recommended start, and the picked land's line says its climate. Under xvfb-run where
installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_climate100():
    args = ["--script", "res://tools/ui_climate100_check.gd"]
    if shutil.which("xvfb-run"):   # the leaf is read off the screen: a display where there is one
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
