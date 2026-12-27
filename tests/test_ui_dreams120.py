"""1.2 help dreams on the screen (game/tools/ui_dreams120_check.gd): after a night with something just met,
one page like the in-between pages, Wake to close it, none the night after, none with the setting off.
Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_dreams120(tmp_path):
    args = ["--script", "res://tools/ui_dreams120_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--help-dreams"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
