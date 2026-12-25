"""0.99.1 on the screen (game/tools/ui_npe0991_check.gd), the designer's NPE notes: the chest under
Craft, not Build; the pets' and villagers' blues swapped; statuses (Drenched, a sickness, a ward) on
their own coloured row between the weather and the needs; calligraphy's paper parchment, not ruled."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_npe0991(tmp_path):
    args = ["--fixed-fps", "60", "--script", "res://tools/ui_npe0991_check.gd", "--",
            "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):   # the parchment is read off the screen: a display where there is one
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot(*args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
