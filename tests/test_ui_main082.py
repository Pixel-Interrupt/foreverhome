"""0.82 UI, the main screens on the real screen (game/tools/ui_main082_check.gd): the map's buttons
a picture over their word and no taller for it, the menu's buttons pictures and Music and Effects
small picture switches, folds in the fold look, no grey words to tap, Craft and Build's missing
inputs a red picture and number inside the button, headings full size, progress bars blue, the
Character sheet in sections, Skills, News, Realm and the band's sheet, everything inside 411 px.
Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_main082(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_main082_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=1200)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_main082_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
