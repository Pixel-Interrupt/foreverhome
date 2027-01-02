"""1.7 (assets_in_that_look): light that shows what a thing is doing, and ground that differs from tile to tile, on the real
screen (game/tools/ui_look170_check.gd, under xvfb-run where installed, else headless)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_look170(tmp_path):
    args = ["--script", "res://tools/ui_look170_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--world-seed", "7"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
