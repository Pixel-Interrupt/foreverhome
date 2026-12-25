"""0.72 on the screen (game/tools/ui_map072_check.gd): the home's ground drawn on the map and the
land map, following it as the household builds; every other village seen outlined in a colour of
its own, the home keeping its parchment; Menu → Realm's villages, by what has been heard
(ways, people, standing, trouble, dated) and "Nothing heard." for one only seen; the fescue
meadow's long wavy blades; Help. Under xvfb-run where installed (pictures into
build/logs/map072/), else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_map072(tmp_path):
    if shutil.which("xvfb-run"):
        shots = ROOT / "build" / "logs" / "map072"
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_map072_check.gd", "--",
                            "--world-dir", str(tmp_path), "--shots", str(shots)], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_map072_check.gd", "--",
                          "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
