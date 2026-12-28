"""1.3.2: the screens after a first play of 1.3.1: the smelter's sheet and the rest, a scenario an ask
(game/tools/ui_play132_check.gd, under xvfb-run where installed, else headless), and the smelter's switch in
the simulation (game/tools/check_smelter132.gd)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot, tool


def test_smelter132():
    code, out = tool("check_smelter132", timeout=600)
    assert code == 0 and "ALL PASS" in out, out


def test_play132(tmp_path):
    args = ["--script", "res://tools/ui_play132_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--help-dreams"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
