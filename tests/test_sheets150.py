"""1.5: the second batch of approved screen changes, a check an ask: the simulation's half
(game/tools/check_sheets150.gd) and the screens (game/tools/ui_sheets150_check.gd, and ui_layout150_check.gd for
every sheet's size and layout; under xvfb-run where installed, else headless)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_sheets150():
    code, out = godot("--script", "res://tools/check_sheets150.gd", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_ui_sheets150(tmp_path):
    _screen("ui_sheets150_check", tmp_path)


def test_ui_layout150(tmp_path):
    """Every sheet the game opens, one of two sizes, its few buttons at its foot."""
    _screen("ui_layout150_check", tmp_path)


def _screen(tool, tmp_path):
    args = ["--script", f"res://tools/{tool}.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
