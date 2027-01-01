"""1.6 (strangers_unease, unease_name, band_scouting): strangers whose business nobody can explain, and bands that look
before they rob: the simulation's half (game/tools/check_unease160.gd, check_scouts160.gd) and the screens
(game/tools/ui_unease160_check.gd, under xvfb-run where installed, else headless)."""
import shutil
import subprocess

import pytest
from conftest import GAME, GODOT, godot, tool


@pytest.mark.parametrize("name", ["check_unease160", "check_scouts160"])
def test_unease160(name):
    code, out = tool(name, timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_ui_unease160(tmp_path):
    args = ["--script", "res://tools/ui_unease160_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
