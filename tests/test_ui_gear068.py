"""0.68 on the real screen (game/tools/ui_gear068_check.gd): the Pack's Equipped shows every slot, an
empty one a greyed outline whose card says what goes there and how it is made; a coin pouch is a row
of its own with its coin, the rest under Carried; a villager's sheet shows the empty places; several
toasts at once all stay up, level-ups sharing one; the fire's row says "Add firewood"; holding a craft
row names its tool; a plan's materials go green when carried. At the phone's size under xvfb-run
where that is installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_gear068_screen(tmp_path):
    args = ["--script", "res://tools/ui_gear068_check.gd", "--", "--world-dir", str(tmp_path)]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
