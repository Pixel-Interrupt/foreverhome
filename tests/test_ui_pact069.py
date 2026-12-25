"""0.69 on the real screen (game/tools/ui_pact069_check.gd): Talk with another village's head shows
"Pacts with <village>"; offer, ask, ally and demand each behind a second tap ("Not now" first) with
the tithe picked; the answer comes back with its reason. Realm (over Pack; the menu still fits) lists
the village's pacts and others' with tithe, days to the next, standing and threats; a pact's card
ends it behind a second tap; the map draws the pact lines; a head's asking is a petition; Help."""
from conftest import godot


def test_ui_pact069(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_pact069_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
