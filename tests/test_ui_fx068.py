"""0.68 on the real screen (game/tools/ui_fx068_check.gd): every spell's effect glows at night, each
in the spell's own `glow` colour from its data: a bolt's flight and trail (embers, ice, a flash,
dust), the bursts, a dark drain, what is held (hearthglow, ward, glimmer, Keep on a pack and a store,
the rite's channel, auras), enchanted things carried, a quickened field; bursts and flights capped.
Under xvfb-run at the phone's size where installed (the night shots into build/logs/fx068/ and the
brightness checks), else headless (the drawing runs, no pictures)."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_fx068(tmp_path):
    shots = ROOT / "build" / "logs" / "fx068"
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_fx068_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world", "--no-title", "--shots", str(shots)], capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fx068_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
