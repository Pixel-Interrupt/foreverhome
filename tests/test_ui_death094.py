"""0.94, the death flow and starting again on the screen (game/tools/ui_death094_check.gd): the life
pages after a death (the death first, the closing card last, a reload mid-way brings them back), the
title, Begin again (the name suggested from the naming cultures and typed, Arrive in a village and
Begin on a new land with icons, Menu with the death panel behind), a village chosen, Menu → New
character for the living, then a second death through to a new land. Under xvfb-run where installed,
else headless (on a made map: --made-map)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_death094(tmp_path):
    args = ["--script", "res://tools/ui_death094_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--made-map"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
