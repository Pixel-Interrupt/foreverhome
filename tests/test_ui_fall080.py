"""0.80 on the real screen (game/tools/ui_fall080_check.gd, 411x888): the fight's warning line over
the log (the next Ward leaves you exhausted; too spent to cast; nothing when rested or off a fight);
a collapse mid-fight keeps the fight's screen with no night until it is over, says so on the line and
in the log, and the player takes no turn; then the night. Under xvfb-run where installed, else
headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_fall080(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_fall080_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fall080_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
