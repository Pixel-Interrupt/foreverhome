"""0.83.3 on the real screen (the designer's playtest notes): no row's words or chips leave their
button (the Cast list, the Stance sheet, Craft, heavy made-up rows); the grounds' names over what is
built, "<Village> Border" and "<Village> Influence"; the need arrows hold what they show; "Ask to live
at" on a second tap; the band's orders in one fold; plans under Craft; a shrine's god at the top of its
sheet and glowing over it on the map; crows that take off when someone comes near
(game/tools/ui_play0833_check.gd). Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_play0833(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_play0833_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_play0833_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
