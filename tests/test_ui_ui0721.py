"""The designer's notes on the screen (game/tools/ui_ui0721_check.gd): petitions are answered
from Talk, not the menu (a row heading every Talk tab, the Talk button in the hearth's colour
while one waits); the main map draws village borders as lines with no fill, the land map keeps
its fill; Help's words. Under xvfb-run where installed (pictures into build/logs/ui0721/), else
headless. Also: no screen words still send the player to the menu for a petition."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_ui0721(tmp_path):
    if shutil.which("xvfb-run"):
        shots = ROOT / "build" / "logs" / "ui0721"
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_ui0721_check.gd", "--",
                            "--world-dir", str(tmp_path), "--shots", str(shots)], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_ui0721_check.gd", "--",
                          "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_no_menu_route_to_petitions():
    for rel in ["view/main.gd", "view/help.gd", "view/menu_panel.gd", "view/event_text.gd"]:
        text = (GAME / rel).read_text()
        assert "Answer the petition" not in text, rel
