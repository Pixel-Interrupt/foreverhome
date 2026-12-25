"""0.98 (npe_switch) on the screen: "Try as a new player" and "Back to my world"
(game/tools/ui_npe098_check.gd headless; game/tools/ui_npe098_boot_check.gd from the loading screen
with its title, under xvfb-run where installed). The real world is founded, put aside whole, a
trial begun as a first launch (the new-world screens, the dream's offer), the way back offered by
the menu, the title, and a trial's Begin again, and the real world back byte for byte."""
import shutil
import subprocess

import pytest

from conftest import GAME, GODOT, godot


def test_ui_npe098(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_npe098_check.gd", "--",
                      "--world-dir", str(tmp_path / "world"), "--new-world", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out


def test_ui_npe098_from_the_loading_screen(tmp_path):
    if not shutil.which("xvfb-run") or not shutil.which(GODOT):
        pytest.skip("needs xvfb-run and Godot: the title is not made headless")
    p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                        "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_npe098_boot_check.gd",
                        "--", "--world-dir", str(tmp_path / "world")], capture_output=True, text=True, timeout=1800)
    out = p.stdout + p.stderr
    assert "SCRIPT ERROR" not in out, out
    assert p.returncode == 0 and "ALL PASS" in out, out
