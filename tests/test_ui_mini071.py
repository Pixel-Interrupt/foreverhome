"""0.71 (playtest: "MINIGAME COMPLEXITY should rise with level like the magic game's, not just
speed"), game/tools/ui_mini071_check.gd: every lesson game is built more involved tier by tier of
the player's level in the skill; a beginner's round plays move for move as 0.70's did (its
minigames.gd is taken from the 0.70 commit and loaded beside today's); a perfect round scores 1.0
and an idle one about 0 at every tier; every tier draws; the top tier fits the phone's 411 x 888
screen with its targets big enough to tap. Under xvfb-run where installed (the top tier's pictures
into build/logs/mini071/), else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot

THE_070 = "c074746"   # 0.70.0's last commit on word: the beginner's game is held to it


def _old(tmp_path):
    try:
        src = subprocess.run(["git", "show", f"{THE_070}:game/view/minigames.gd"], cwd=ROOT,
                             capture_output=True, text=True, timeout=60, check=True).stdout
    except (OSError, subprocess.SubprocessError):
        return []
    path = tmp_path / "minigames070.gd"
    path.write_text(src)
    return ["--old", str(path)]


def test_ui_mini071(tmp_path):
    old = _old(tmp_path)
    if shutil.which("xvfb-run"):
        shots = ROOT / "build" / "logs" / "mini071"
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_mini071_check.gd", "--",
                            *old, "--shots", str(shots)], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_mini071_check.gd", "--", *old, timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    if old:
        assert "move for move" in out, out


def test_mini071_markup():
    src = (GAME / "view" / "minigames.gd").read_text()
    assert "func tier(level: float)" in src and '"more":' in src
    main = (GAME / "view" / "main.gd").read_text()
    assert "minigames.open(sk, teacher.name, float(pc.skills.get(sk, 0.0))" in main   # the player's level sets the tier (1.1: and a lesson's first game)
