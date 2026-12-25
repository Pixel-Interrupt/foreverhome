"""0.85 (realm): a row for each fuel (firewood first, charcoal kept for smelting); your own village
at the top of Realm (people, head, drive in plain words, covenant, food, defences) and its roster
(gear and stance a row, Talk for those in sight); prayers themed by god; Craft's materials first
(game/tools/ui_realm085_check.gd). Under xvfb-run where installed, else headless."""
import json
import re
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_every_god_has_prayers():
    gods = json.loads((GAME / "data/config/gods.json").read_text(encoding="utf-8"))["gods"]
    for g in gods["list"]:
        lines = g.get("prayer_words", [])
        assert len(lines) >= 3, g["id"]
        assert all(line and line.lower() not in ("amen", "amen.") for line in lines), g["id"]
    assert len(gods.get("godless_prayer_words", [])) >= 2


def test_no_bare_amen_on_the_screen():
    text = (GAME / "view/main.gd").read_text(encoding="utf-8")
    assert not re.search(r'float_text\([^)]*"Amen"', text)


def test_ui_realm085(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_realm085_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_realm085_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
