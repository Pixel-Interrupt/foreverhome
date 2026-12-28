"""1.3 (talk_sheet_redo), 1.3.1 (talk_rows and the rest): a villager's Talk sheet: Close at the foot, the tabs
About, Ask, Kindness, and Family over it (Ask first), Chat right over the tabs on every tab, the header on every
tab, the full screen on every tab, asks one to a line in the designer's order with what can't be asked last, every
button pictured, and nothing of the old sheet dropped (game/tools/ui_talk130_check.gd). Under xvfb-run where
installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_talk130(tmp_path):
    args = ["--script", "res://tools/ui_talk130_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
