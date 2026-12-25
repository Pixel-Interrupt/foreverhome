"""0.49: the title comes up while the game loads behind it (view/boot.gd); a tap before the
game is ready waits and says so, and the game under the title was built whole first
(game/tools/check_title049.gd). The title is never made headless, so this needs a display:
it runs under xvfb-run where that is installed, and is skipped elsewhere."""
import shutil
import subprocess

import pytest

from conftest import GAME, GODOT


def test_title_while_loading(tmp_path):
    if not shutil.which(GODOT) or not shutil.which("xvfb-run"):
        pytest.skip("needs Godot and xvfb-run")
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                        "--resolution", "411x888", "--script", "res://tools/check_title049.gd", "--",
                        "--world-dir", str(tmp_path)], capture_output=True, text=True, timeout=600)
    out = p.stdout + p.stderr
    assert "SCRIPT ERROR" not in out, out
    assert p.returncode == 0 and "ALL PASS" in out, out
