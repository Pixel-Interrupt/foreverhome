"""0.68: the Arena playtest's second round on the real screen (game/tools/ui_arena068_check.gd):
each person's stance on their setup row as two pictures, a tap on the row opens it (the switch
alone puts them in or out), only the ways they can fight offered, the choice used by their copy,
kept for the next match and never touching the real person; the zoom set once as a match opens and
never again by itself; a person's sheet with healing and warding given and received."""
from conftest import godot


def test_arena068_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_arena068_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
