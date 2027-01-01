"""1.6.2 (game/tools/ui_steady160_check.gd): a list whose scroll bar comes and goes never lays itself out for ever, which froze
the game and then brought it down: the check sees the old way go round, and the new one settle. At a tall phone's size (it is a
matter of pixels), so only where there is a screen to have one on."""
import shutil
import subprocess

import pytest
from conftest import GAME, GODOT


@pytest.mark.skipif(not shutil.which("xvfb-run"), reason="a headless window has no phone's size")
def test_ui_steady160(tmp_path):
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3", "--resolution", "411x959",
                        "--script", "res://tools/ui_steady160_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world",
                        "--no-title", "--world-seed", "7"], capture_output=True, text=True, timeout=600)
    out = p.stdout + p.stderr
    assert p.returncode == 0 and "SCRIPT ERROR" not in out and "ALL PASS" in out, out
