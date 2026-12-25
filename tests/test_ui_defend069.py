"""0.69 on the real screen (game/tools/ui_defend069_check.gd): an ally refuses a band and the
player, heading home, gets the call to arms: the card says who is attacked, by whom, how many could
go and the walk; Send fighters opens the picker, a tap picks or drops someone, Send sets them out;
a levy's Refuse asks again first ("Leave it" goes back) and refusing breaks the word; I'll come
closes the card with where to be. Under xvfb-run at the phone's size where installed, else
headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_defend069(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_defend069_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_defend069_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
