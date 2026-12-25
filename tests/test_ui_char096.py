"""0.96 on the screen (game/tools/ui_char096_check.gd): the god's page of creation (No god and six
tarot cards with pros and cons, a tap chooses, Ready says it); the head's card about a covenant
breaker (Tell them to leave, Let it go; the toast says who told whom); Talk's "Tell them to leave"
for a head, with a confirm; the Almanac's sickness page says how to treat it; the Character sheet's
large picture in what they have on. Under xvfb-run where installed, else headless (on a made map)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_char096(tmp_path):
    args = ["--script", "res://tools/ui_char096_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--made-map"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
