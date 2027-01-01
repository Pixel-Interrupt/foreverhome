"""1.6 the land (game/tools/check_land160.gd, systems/imprint.gd): sung woods come faster, between the huts
too, and clear of all that is built and walked; dug and smoked-over ground stays brown; soot rises and
washes off, and is saved; game keeps away from pits and a working smelter in every yield, and walking
about; fish keep away from the muck; turf by a full pen keeps the woods out; the hauled road widens, near
the player and far off, and raiders take it; stone paths wear smooth, out of sight too; and all of it goes
on the same after a reload. On the screen (game/tools/ui_land160_check.gd): stone paths varied and worn,
soot, bare turf, and the inspector's words. Under xvfb-run where installed (pictures into
build/logs/land160/), skipped without it: it reads the screen."""
import shutil
import subprocess

import pytest
from conftest import GAME, GODOT, ROOT, tool


def test_land160():
    code, out = tool("check_land160", timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.skipif(not shutil.which("xvfb-run"), reason="reads the screen: needs xvfb-run")
def test_land160_screen(tmp_path):
    shots = ROOT / "build" / "logs" / "land160"
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                        "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_land160_check.gd", "--",
                        "--world-dir", str(tmp_path), "--no-new-world", "--no-title", "--world-seed", "7",
                        "--shots", str(shots)], capture_output=True, text=True, timeout=1500)
    out = p.stdout + p.stderr
    assert "SCRIPT ERROR" not in out, out
    assert p.returncode == 0 and "ALL PASS" in out, out
