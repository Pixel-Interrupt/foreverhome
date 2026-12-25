"""0.94, the designer's notes of 2026-12-18 on the screen (game/tools/ui_ui094_check.gd): the Talk and
Character sheets show a person's people and naming culture; falling ill and getting over it are
toasted; drinking at a well says the well; a store with no food says there's none; Add firewood with
none carried takes it from the hut's store; and of 2026-12-19: a draught on the belt isn't listed again
under Carried; a broken snare (or a cracked staff) is its own red toast; a browser at your young
planting is toasted; the temple is drawn 3x3; a toast stays where it was when a sheet opens, and a tap
puts the toasts away without reaching the sheet or the map beneath. Under xvfb-run where installed, else headless (on a made
map: --made-map)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_ui094(tmp_path):
    args = ["--script", "res://tools/ui_ui094_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--made-map"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
