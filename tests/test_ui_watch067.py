"""0.67 on the real screen (game/tools/ui_watch067_check.gd): a band's demand and its card once
refused say "The village will post a watch"; a hold on the minimap opens a flag's note box standing
above the phone's keyboard (a keyboard height stood in for: the dev PC has none); Place flag puts the
pennant on the minimap and on the big map with its note; saved and loaded it is on both again; a
tap on it reads it and Remove takes it away. Under xvfb-run at the phone's size where installed,
else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_watch067(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_watch067_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_watch067_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
