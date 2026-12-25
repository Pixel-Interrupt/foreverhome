"""0.84 (dream) on the real screen (game/tools/ui_dream084_check.gd; view/dream_view.gd): "Dream first?"
after a new world, modal; "No, wake now" changes nothing; "Dream first" swaps in the isle with the
banner and the pulsing outline on the control to press, steps advancing on the acts; the Menu is the
dream's own; nothing is saved while dreaming; "Wake up" brings the real world back as it was. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_dream084(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_dream084_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_dream084_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
