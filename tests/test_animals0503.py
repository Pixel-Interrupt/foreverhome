"""0.50.3: no animal teleports (game/tools/check_animals0503.gd): every kind in data/animals,
and the risen dead, go at most one tile a simulation step whatever they are doing, prey at a
believable pace going about (walk_seconds unchanged in a fight), each step kept for the map to
draw; a tamed animal walks over rather than being set down; nothing spawns in view."""
from conftest import godot


def test_animals0503():
    code, out = godot("--script", "res://tools/check_animals0503.gd", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
