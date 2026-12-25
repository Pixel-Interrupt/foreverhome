"""0.93, the designer's notes of 2026-12-17 on the screen (game/tools/ui_ui093_check.gd): offer and
petition cards open centred with no button over the pad, their buttons ignore taps for a moment, a
tap beside them does nothing; the headship card's two answers; Build's "Plan a path as I walk" with
an icon, on and off, and the plan underfoot taken off; Take up wears the spade; beside reeds, Drink
says so. Under xvfb-run where installed, else headless (on a made map: --made-map)."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_ui093(tmp_path):
    args = ["--script", "res://tools/ui_ui093_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world", "--made-map"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
