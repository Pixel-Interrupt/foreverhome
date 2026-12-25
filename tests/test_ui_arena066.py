"""0.66: the Arena on the real screen, headless (game/tools/ui_arena066_check.gd): Menu → the Arena
(practice) → setup (your side, opponents, grounds, the sliders with
their exact values) → a match that runs by itself from the start (0.67.1: no more "let it run") to
its card (rounds, each person, the winner) → Again (Fight off pauses it, on runs it; Flee ends it) → Leave: the real world back
exactly as it was, its clock unmoved, nothing written to its save while away."""
from conftest import godot


def test_arena066_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_arena066_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
