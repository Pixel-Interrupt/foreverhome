"""1.6 (village_whereabouts): where the villages are is something people know and pass on: the simulation's half
(game/tools/check_whereabouts160.gd) and the screens (game/tools/ui_whereabouts160_check.gd, under xvfb-run where
installed, else headless)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot, tool


def test_whereabouts160():
    code, out = tool("check_whereabouts160", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_ui_whereabouts160(tmp_path):
    args = ["--script", "res://tools/ui_whereabouts160_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
