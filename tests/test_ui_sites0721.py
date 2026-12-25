"""0.72.1 on the screen (game/tools/ui_sites0721_check.gd): zoomed in, the land map names each
ruin or site found with the searches it has left (or searched out), never at the whole map, and
never over another name; a tap on a ruin's square toasts the same at any zoom; the map's help line
says so. Under xvfb-run where installed (pictures into build/logs/sites0721/), else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_sites0721(tmp_path):
    if shutil.which("xvfb-run"):
        shots = ROOT / "build" / "logs" / "sites0721"
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_sites0721_check.gd", "--",
                            "--world-dir", str(tmp_path), "--shots", str(shots)], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_sites0721_check.gd", "--",
                          "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
