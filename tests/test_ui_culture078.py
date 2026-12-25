"""0.78 on the real screen (game/tools/ui_culture078_check.gd): Realm's borders and draw rows, the
borders on the map and the land map, and the take-in, yield and stay petitions. Under xvfb-run where
installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_culture078(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_culture078_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_culture078_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
