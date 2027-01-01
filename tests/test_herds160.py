"""1.6 herds and hides (game/tools/check_herds160.gd): three hides from a cow and one from a pig, none
from the starved; an older world's cowhides made three hides each, once; pelts for an ordinary hunter; a
snare line for a household short of hides; an oxcart's hides; the winter's killing reckoned from the feed,
in every tier and the player's own village; cats and dogs never slaughtered, and strays in the food chain;
word of the feral herds. On the screen (game/tools/ui_herds160_check.gd): the land map's question
marks in a colour and a frame each, the legend above it, and a herd's mark tapped and gone. Under
xvfb-run where installed (pictures into build/logs/herds160/), else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot, tool


def test_herds160():
    code, out = tool("check_herds160", "--fixtures", str(ROOT / "fixtures" / "saves" / "releases"), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_herds160_screen(tmp_path):
    if shutil.which("xvfb-run"):
        shots = ROOT / "build" / "logs" / "herds160"
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_herds160_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world", "--shots", str(shots)], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_herds160_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
