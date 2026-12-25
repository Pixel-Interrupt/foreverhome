"""0.96, the designer's 12-17 playtest notes and the answers to 0.95: piles weather (iron, stone,
and food aside), the craft warning names its cause, only a village's head renames it, influence lines
meet halfway, a boat passes a bay and stops at a fork three deep, a far sung sapling grows wild,
felling covenants keep out of each other's bounds, the News filters, tall tales (false sites and
ore); the designer's newest world (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone
above the checkout) loads, runs through a day's turn, and a reload goes on the same
(game/tools/check_polish096.gd). The screen's half is ui_polish096_check.gd."""
import os
import shutil
import subprocess
from pathlib import Path

from conftest import GAME, GODOT, ROOT, godot, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        if pulls:
            return str(pulls[-1])
    return ""


def test_polish096():
    w = _world()
    code, out = tool("check_polish096", *(["--playtest", w] if w else []), timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out


def test_polish096_screen(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_polish096_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_polish096_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
