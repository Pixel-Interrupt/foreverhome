"""0.67.1: the Arena playtest's fixes on the real screen, headless (game/tools/ui_arena0671_check.gd):
each person's In/Out a switch that flips without the sheet bouncing (its height, scroll and place
unchanged), no Let it run, no "bout" on any Arena screen or Help's page; a match starts at once on
every ground against every opponent (the Fight toggle on, the player in it, time running, a blow
within minutes), framed wide enough to see both sides; a drag pans the map, Centre brings it back;
the card's rows icons and numbers, a tap opens what that person did; every match one line of the
log, nothing else written; Leave: the real world as it was."""
from conftest import godot


def test_arena0671_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_arena0671_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert "ARENA match 1:" in out, out   # the logcat line
