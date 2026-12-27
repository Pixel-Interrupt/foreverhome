"""1.0 (inbetween_screens) on the screen (game/tools/ui_between100_check.gd): from a true first
start, "Dream first" brings up five full-screen points of how the game works before the dream (need,
time that waits, fights that play themselves, no classes, one world that outlives you), each with
its own little scene; Next and Back go between them, time stands still under them, and the last
goes into the dream's first night."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_between100(tmp_path):
    args = ["--fixed-fps", "60", "--script", "res://tools/ui_between100_check.gd", "--",
            "--world-dir", str(tmp_path), "--new-world"]
    if shutil.which("xvfb-run"):   # the words' fit is read off a real screen where there is one
        p = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 411x888x24", GODOT, "--path", str(GAME),
                            "--rendering-driver", "opengl3", "--resolution", "411x888"] + args,
                           capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot(*args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 55, out


def test_between100_markup():
    """The offer's Dream first goes through the screens, and the screens' last button begins it."""
    dream = (ROOT / "game" / "view" / "dream_view.gd").read_text()
    assert 'true, func():\n\t\tm.sheet.close()\n\t\tbetween())' in dream
    assert "m._between().open(m.defs" in dream and "func(): begin())" in dream
    view = (ROOT / "game" / "view" / "between_screens.gd").read_text()
    assert "Ties and cost" in view
    pages = view.split("const PAGES", 1)[1].split("\n]", 1)[0]
    assert pages.count('"scene": ') == 7   # (1.2: magic second, finding out more second to last)
    assert '"scene": "dream"' in view   # (1.2: the help dream's one page)
