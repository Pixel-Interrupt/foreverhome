"""0.84 (words): the teaching words say talk, not hold; the Mood sheet says whose weights; the
Character sheet has no nature row and calls the life aim a purpose; every sheet.more card fits the
phone's portrait screen, scrolling inside itself when its words are taller
(game/tools/ui_words084_check.gd). Under xvfb-run where installed, else headless."""
import re
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_teaching_says_talk():
    for path in (GAME / "sim").rglob("*.gd"):
        text = path.read_text(encoding="utf-8")
        assert not re.search(r"stay close,? and hold", text), path


def test_ui_words084(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_words084_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_words084_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
