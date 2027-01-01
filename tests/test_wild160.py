"""1.6 the land, the second half (game/tools/check_wild160.gd, systems/gone_wild.gd): herbs and dye plants seed
themselves where they're gathered and crowd out food, bare reeds leave fewer fish, mushrooms like a little magic and
not a lot, bushes come up along the fields, a drill yard is trodden to earth, fighters clear the woods, it goes on the
same after a reload, and a made world left alone shows it. On the screen (game/tools/ui_wild160_check.gd):
woad in flower where it has run wild and the long press that says so, flowers along a field, and glowing mushrooms;
under xvfb-run where installed (pictures into build/logs/wild160/), skipped without it: it reads the screen."""
import shutil
import subprocess

import pytest
from conftest import GAME, GODOT, ROOT, tool


def test_wild160():
    code, out = tool("check_wild160", timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.skipif(not shutil.which("xvfb-run"), reason="reads the screen: needs xvfb-run")
def test_wild160_screen(tmp_path):
    shots = ROOT / "build" / "logs" / "wild160"
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                        "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_wild160_check.gd", "--",
                        "--world-dir", str(tmp_path), "--no-new-world", "--no-title", "--world-seed", "7",
                        "--shots", str(shots)], capture_output=True, text=True, timeout=1500)
    out = p.stdout + p.stderr
    assert "SCRIPT ERROR" not in out, out
    assert p.returncode == 0 and "ALL PASS" in out, out
