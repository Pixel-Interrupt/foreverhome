"""1.3: the small screen fixes on the real screen (game/tools/ui_small130_check.gd): "Tap to pause", "Smelt
steel", the load let go named, no draught under can't do, the Storage tab, the version on Settings, inputs green
and red, quality glows in a chest, worn gear says so, and rubble under snow. Under xvfb-run where installed, else
headless. Also: a public build says "Public Release" (scripts/build_apk.sh --public sets the project setting)."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_small130(tmp_path):
    args = ["--script", "res://tools/ui_small130_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1800)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_a_public_build_says_public_release():
    project = (GAME / "project.godot").read_text(encoding="utf-8")
    assert "\nbuild/kind=" in project, "project.godot has no build/kind for the Settings sheet"
    build = (ROOT / "scripts" / "build_apk.sh").read_text(encoding="utf-8")
    assert 'build/kind="Public Release"' in build, "build_apk.sh --public doesn't set the build's kind"
