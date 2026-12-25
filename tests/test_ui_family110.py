"""1.1 family_tree on the screen (game/tools/ui_family110_check.gd): the family sheet as a tree, a
row a generation, inside 411 px (a big row wraps), names in their map colours, the dead marked, and
a tap on a name opening that person's story."""
import shutil
import subprocess

import pytest

from conftest import GAME, GODOT


def test_ui_family110(tmp_path):
    if not shutil.which(GODOT) or not shutil.which("xvfb-run"):
        pytest.skip("needs Godot and xvfb-run (the layout is read off a real screen)")
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                        "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_family110_check.gd", "--",
                        "--world-dir", str(tmp_path), "--no-new-world", "--no-title"],
                       capture_output=True, text=True, timeout=1500)
    out = p.stdout + p.stderr
    assert "SCRIPT ERROR" not in out, out
    assert p.returncode == 0 and "ALL PASS" in out, out
