"""1.7 (pen_front_over; the designer: "it looks like they've escaped"): a pen's front rail and gate drawn
over the beasts and people inside it, in summer and winter, a pen joined on and a worn one; its back under them, and
whoever walks before it in front (game/tools/ui_pens170_check.gd). Pixels are read, so under xvfb-run only."""
import shutil
import subprocess

import pytest

from conftest import GAME, GODOT


@pytest.mark.skipif(not shutil.which("xvfb-run"), reason="reads the screen's pixels")
def test_ui_pens170(tmp_path):
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3", "--resolution", "411x888",
                        "--fixed-fps", "60", "--script", "res://tools/ui_pens170_check.gd", "--", "--world-dir", str(tmp_path),
                        "--no-title", "--no-new-world", "--world-seed", "7"], capture_output=True, text=True, timeout=900)
    out = p.stdout + p.stderr
    assert p.returncode == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
