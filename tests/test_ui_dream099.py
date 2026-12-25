"""0.99 (npe_three_isles, npe_teach_basics, npe_showcase, npe_vision_scenes, npe_vision_villages,
npe_wait_auto, npe_campfire_step) on the real screen (game/tools/ui_dream099_check.gd): the three
nights of the tutorial dream, the apprenticeship chosen between the first and the second, and the
Vision's scenes, at 411 x 888. Under xvfb-run where installed, else headless (no screenshots)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_dream099(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_dream099_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_dream099_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
