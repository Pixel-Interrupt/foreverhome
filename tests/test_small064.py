"""0.64: cats, rods and the name box (game/tools/check_small064.gd): cats eat cooked and smoked fish
and meat as well as raw and dried, what keeps least first, and stay out of the winter's fodder;
stone and iron fishing rods make fishing quicker in the bubble, the hourly tier and the day step,
and a fishing household makes one (a smith forges the iron one); a named cat is called by its name.
On the screen (game/tools/ui_small064_check.gd): a stray taken in and named is called by its name
on the map, and a line typed in (the cat's name, a village's, Help's search) sits above the phone's
keyboard (a keyboard height stood in for: the dev PC has none). The screen check runs at the phone's
size under xvfb-run where that is installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot, tool


def test_small064():
    code, out = tool("check_small064", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_small064_screen(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_small064_check.gd", "--",
                            "--world-dir", str(tmp_path)], capture_output=True, text=True, timeout=600)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_small064_check.gd", "--",
                          "--world-dir", str(tmp_path), timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
