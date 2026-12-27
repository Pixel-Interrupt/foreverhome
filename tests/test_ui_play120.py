"""1.2, the designer's playtest notes of 2026-12-25 on the screen (game/tools/ui_play120_check.gd): the
weather line whole atop The year; no "Cat grazes" row; The year's words to docs/WRITING.md; the Health
sheet says what each effect on the player means; the big left button's word (Wait, the work's verb,
Pause) and a picture to match, legible, the d-pad unmoved; the menu's pictures further in. Under
xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_play120(tmp_path):
    args = ["--script", "res://tools/ui_play120_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_play120_markup():
    view = GAME / "view"
    card = (view / "year_card.gd").read_text()
    assert 'not a.livestock.get("grazes", []).is_empty()' in card   # no row for a kind that grazes in no season
    assert '"%s about"' not in card and '"%dh light"' not in card
    assert "func full_status_line" in (view / "main.gd").read_text()
