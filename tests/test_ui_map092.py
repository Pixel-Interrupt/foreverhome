"""0.92 (old maps) on the real screen (game/tools/ui_map092_check.gd): the minimap on parchment,
"World map" in a hand over the world, "<region> - this region" over the land, the lands been to drawn
as little seasonal pictures and the rest blank. Pictures go to build/logs/map092. Under xvfb-run
where installed, else headless (on a made map: --made-map)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_map092(tmp_path):
    args = ["--script", "res://tools/ui_map092_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--made-map"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
