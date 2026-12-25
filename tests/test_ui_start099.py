"""0.99 on the screen (game/tools/ui_start099_check.gd): the apprenticeship card after the dream's
"No, wake now" (modal, a picture a row, Choose for me, the title, first use, and master said), the
hollow art's warning, a stance card's chosen picture in the editor, the list, and the Stance sheet,
and Sing with the tree played with real taps. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_start099(tmp_path):
    args = ["--script", "res://tools/ui_start099_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
