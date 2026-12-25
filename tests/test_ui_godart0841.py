"""0.84.1 on the real screen: the gods' cards on the Follow rows and the shrine's sheet, each god's
constellation over its shrines on the map, 3 / 5 / all stars by level (game/tools/ui_godart0841_check.gd).
Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_godart0841(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_godart0841_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world", "--no-title"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_godart0841_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", "--no-title", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
