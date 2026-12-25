"""0.91.1, the designer's playtest notes on 0.91, on the real screen (game/tools/ui_screen0911_check.gd):
a log on the fire redraws Do in place (never hidden, the button under the thumb, the scroll kept);
grubbed ground drawn as the wood's floor; the trail's first tile lit; spell scrolls read from Cast;
food days in the pack; the explored map the main map's view; the minimap paints paths and what is
built; Treat through Talk and Who needs you, a cough treated beside a lasting limp; a lasting limp
leaves the chip on Mood. On the designer's world when its pull is to hand (FH_PULLS, else
build/logs/phone above the checkout), else a fresh one. Under xvfb-run where installed, else headless."""
import os
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_screen0911(tmp_path):
    extra = ["--pulls", os.environ["FH_PULLS"]] if os.environ.get("FH_PULLS") else []
    args = ["--script", "res://tools/ui_screen0911_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"] + extra
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
