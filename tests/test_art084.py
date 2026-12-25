"""0.84 (art): the forge's three mockups behind one constant and the elf-grown glow lamp
(game/tools/check_art084.gd); on the real screen, the lamps drawn lit and spent with their light,
and the store sheet's animal feed line giving the winter's want against the feed put by while they
graze (game/tools/ui_art084_check.gd). Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot, tool


def test_art084():
    code, out = tool("check_art084", timeout=300)
    assert code == 0 and "ALL PASS" in out, out


def test_art084_mockups(tmp_path):
    code, out = tool("mock_art084", "--out", str(tmp_path), timeout=300)
    assert code == 0, out
    for name in ["forge_A", "forge_B", "forge_C", "forge_mockups"]:
        assert (tmp_path / f"{name}.png").stat().st_size > 1000, out


def test_art084_screen(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_art084_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_art084_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
