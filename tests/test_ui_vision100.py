"""1.0 (vision_no_black, vision_scenes_more, vision_villages_flavour) on the real screen
(game/tools/ui_vision100_check.gd): every scene of the tutorial dream's Vision run to its end at
411 x 888, no frame of any of them showing past the land's edge; the raiders' fires, the traders at
the market, and the wolf hunters by their campfire seen on the screen; each village's homes in view.
Under xvfb-run where installed, else headless (no screenshots, and the frames aren't drawn)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_vision100(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_vision100_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_vision100_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
