"""The designer's screen notes (branch ui072), game/tools/ui_ui072_check.gd: a spell being worked
floats "Casting Warding", not "Wardinging", and every process's and spell's doing word reads right;
two toasts up at most, every one kept for the bell beside the status line (newest first, with the
game's time); a button waiting for its second tap glows light blue until it fires or goes back
(sheets, rows, the menu's Wipe, the new world's Cancel); Zoom a magnifier in the top bar, Realm over
Pack, the Almanac in the village card; Take all on a pile or a store, as much as the pack carries,
and only what was kept for you in someone else's; no "+1 armoury" on the Arena setup's rows. Under
xvfb-run where installed (pictures into build/logs/ui072/, at the phone's 411 x 888), else headless."""
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_ui072():
    if shutil.which("xvfb-run"):
        shots = ROOT / "build" / "logs" / "ui072"
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60", "--script", "res://tools/ui_ui072_check.gd", "--",
                            "--shots", str(shots)], capture_output=True, text=True, timeout=2400)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_ui072_check.gd", timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_ui072_markup():
    view = GAME / "view"
    hud = (view / "hud.gd").read_text()
    assert "const STACK_MOST := 2" in hud and "HISTORY_MOST" in hud   # two toasts up, the rest in the bell's list
    assert 'IconButton.new("zoom"' in hud and 'UI.button("Realm"' in hud and 'UI.button("Zoom"' not in hud
    menu = (view / "menu_panel.gd").read_text()
    assert 'UI.button("Realm"' not in menu and 'UI.button("Almanac"' in menu
    assert "+%d armoury" not in (view / "arena_view.gd").read_text()
    rows = (view / "rows.gd").read_text()
    assert "glow(b, true)" in rows and "glow(b, false)" in rows   # every sure_press lights and unlights
    assert "Rows.glow(_back, true)" in (view / "new_world_screen.gd").read_text()
    assert 'v + "ing"' not in (view / "map_view.gd").read_text()   # one rule: view/doing_words.gd
