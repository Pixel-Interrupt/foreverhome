"""0.95, the forest release on the screen (game/tools/ui_forest095_check.gd): Build → Paths lists the
forest path with its own picture and a tap lays it, drawn unlike forest floor (and forest floor
unlike grass); beside a cairn, Do lists Open the cairn with the cairn's picture, a tap opens it and
toasts what it held; a cairn that holds something glows at night and shimmers by day, an opened one
doesn't. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_forest095(tmp_path):
    args = ["--script", "res://tools/ui_forest095_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
