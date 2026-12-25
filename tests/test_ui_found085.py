"""0.85 on the screen (game/tools/ui_found085_check.gd): a band's ground drawn as a village's influence
is (the dotted line, "<Band> Influence", no land border) on the map and the land map; Realm's
"Step down as head", its second sheet and the toast. Under xvfb-run where installed (pictures into
build/logs/found085/), else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_found085(tmp_path):
    if shutil.which("xvfb-run"):
        shots = ROOT / "build" / "logs" / "found085"
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_found085_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world", "--shots", str(shots)], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_found085_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
