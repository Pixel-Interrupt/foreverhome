"""1.7: Band, Explore in tabs, the places only heard of marked (game/tools/ui_explore170_check.gd). Under xvfb-run where installed, else headless (no screenshots)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_explore170(tmp_path):
    args = ["--script", "res://tools/ui_explore170_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world",
            "--no-title", "--world-seed", "7"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", *args], capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
