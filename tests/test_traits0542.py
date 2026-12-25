"""0.54.2: the player's nature, earned (game/tools/check_traits0542.gd): the player starts with
no traits and an older world's drawn ones are cleared once on load (NPCs keep theirs); each trait
is earned from what the player does (fights, running, healing and giving, new ground, building,
idling while work waits, steady days of work), against its opposite and by a margin, at most two,
fading slowly; each change is told once; with none held everything that reads traits is neutral;
the village sheet names only earned traits for the player; it saves and loads."""
from conftest import godot, tool


def test_traits0542():
    code, out = tool("check_traits0542", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out


def test_traits0542_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_traits0542_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
