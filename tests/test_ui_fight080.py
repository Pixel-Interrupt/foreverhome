"""0.80: the fight's screen redone (game/tools/ui_fight080_check.gd), phone-wide (411x888). The top
bar is one row of icons (Menu, Zoom, Formation, Stance) and no fight bar; along the bottom the fight
log with the bell, the map's own needs bar moved down (two rows, HP and STR on its last chip), and
Fight/Pause at the very bottom; nothing past the right edge; the Stance sheet has the intents,
methods, cards and Flee; the log holds only what you do, what's done to you, and who of either side
is slain and by whom; in a fight only the big moments float; Fight/Pause pauses and goes on. Under
xvfb-run where installed, else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, godot


def test_ui_fight080(tmp_path):
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_fight080_check.gd", "--",
                            "--world-dir", str(tmp_path), "--no-new-world"], capture_output=True, text=True, timeout=900)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fight080_check.gd", "--",
                          "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_no_fight_bar():
    view = GAME / "view"
    assert not (view / "combat_bar.gd").exists()
    hud = (view / "hud.gd").read_text()
    assert 'IconButton.new("menu"' in hud and 'IconButton.new("stance"' in hud and "_needs_grid.reparent(stats_panel" in hud
    main = (view / "main.gd").read_text()
    assert "hud.formation_pressed.connect(_open_formation)" in main and "map_view.hush = hud.in_fight_mode()" in main
