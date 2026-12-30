"""1.3 pits (pit_look, pit_slow, pit_allows): dug-out ground drawn as one big pit, each tile's piece picked
from its neighbours; a pit's edge slower going than its floor, for everyone, the route grid patched to match;
camp things (a tent, a torch, a campfire, a lean-to) may stand in a pit and buildings may not
(game/tools/check_pits130.gd). The screen's side under xvfb-run where installed, else headless
(game/tools/ui_pits130_check.gd)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot, tool


def test_pits130():
    code, out = tool("check_pits130", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out


def test_ui_pits130(tmp_path):
    args = ["--script", "res://tools/ui_pits130_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--no-title", "--world-seed", "7"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
