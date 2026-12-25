"""0.99 social on the screen (game/tools/ui_social099_check.gd): the Talk sheet's chat row says how
much a further chat counts today, and once they're tired of talking it says so (and a toast); "Ask
to be friends" shows its chance; at another household's store the pack sheet says what you store is
kept for you or theirs, and storing water as theirs is a hand lent; a friend's ask to be taught is a
card. Under xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_social099(tmp_path):
    args = ["--script", "res://tools/ui_social099_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
