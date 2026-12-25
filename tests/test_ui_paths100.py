"""1.0 (perf_final) on the screen (game/tools/ui_paths100_check.gd): the paths layer is drawn from one
atlas texture, every tile copied in exactly, with a pixel of its own edge round it."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_paths100(tmp_path):
    args = ["--fixed-fps", "60", "--script", "res://tools/ui_paths100_check.gd", "--",
            "--world-dir", str(tmp_path), "--new-world"]
    if shutil.which("xvfb-run"):   # (the layer is drawn only on a real screen)
        p = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 411x888x24", GODOT, "--path", str(GAME),
                            "--rendering-driver", "opengl3", "--resolution", "411x888"] + args,
                           capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot(*args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out
