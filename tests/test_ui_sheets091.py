"""0.91 sheets on the real screen: Worships and Your family on the Character sheet; an unwell NPC's
Talk sheet says what's wrong near the top and keeps a slice of map in sight; the Band status button and sheet;
the Wait toggle off when a lesson given ends (game/tools/ui_sheets091_check.gd)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_sheets091(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_sheets091_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_sheets091_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
