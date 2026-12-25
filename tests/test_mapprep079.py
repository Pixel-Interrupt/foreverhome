"""0.79: the redraw of what is built, made ahead a slice a frame while walking (MapView
`_prep_step`), is what a whole redraw of the same rect makes, node for node; the view never
reaches the drawn rect's edge while walking; a redraw under way is dropped when something it
drew changes (game/tools/check_mapprep079.gd). Needs a display: run under xvfb-run where that
is installed, skipped elsewhere."""
import shutil
import subprocess

import pytest

from conftest import GAME, GODOT


def test_prepared_redraw_matches_whole(tmp_path):
    if not shutil.which(GODOT) or not shutil.which("xvfb-run"):
        pytest.skip("needs Godot and xvfb-run")
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                        "--resolution", "411x888", "--script", "res://tools/check_mapprep079.gd", "--",
                        "--world-dir", str(tmp_path), "--no-title"], capture_output=True, text=True, timeout=1200)
    out = p.stdout + p.stderr
    assert "SCRIPT ERROR" not in out, out
    assert p.returncode == 0 and "ALL PASS" in out, out
