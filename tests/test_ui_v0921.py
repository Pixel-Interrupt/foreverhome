"""0.92.1, the designer's decisions of 2026-12-17 on the screen (game/tools/ui_v0921_check.gd): old
villages' buildings seen once, the explored area the tiles on screen at any zoom, summer at the
player's row, lands drawn from their real ground, the script title, tabbed sheets full height, a
teach verb per skill, a stranger's god hidden below regard 10. Under xvfb-run where installed, else
headless (on a made map: --made-map)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_v0921(tmp_path):
    args = ["--script", "res://tools/ui_v0921_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--made-map"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
