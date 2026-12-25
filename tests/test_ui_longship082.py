"""0.82, the longship three tiles long on the screen: every facing's hull along its line, the helm
on the centre and the crew on the bow and stern while sailing east, round a turn to north and
lying north-south (0.84: square facings only; a north-east heading lies square), a reversal
showing the facing between, back west to the bank with the bow over the land, moored keeping its facing, its
bow and stern tapped, and the facing through a save (game/tools/ui_longship082_check.gd). Under
xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_longship082(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_longship082_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_longship082_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
