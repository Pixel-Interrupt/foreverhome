"""0.57 on the screen: the fight's screen, the shield in hand, the need arrows, villagers out of
sight, burning writing (game/tools/ui_life057_check.gd); and the weather drawn about the view."""
from pathlib import Path

from conftest import godot

GAME = Path(__file__).resolve().parent.parent / "game"


def test_ui_life057(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_life057_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out


def test_weather_is_drawn_about_the_view():
    # 0.57 (playtest: "the rain animation takes a second to render, so it's only raining on half the
    # screen"): the camera trails the character, so the land in view is about where it looks, not
    # about its node (the character). A guard on the markup: Godot can't show it headless.
    src = (GAME / "view" / "map_fx.gd").read_text()
    body = src.split("func _draw_all()", 1)[1].split("\nfunc ", 1)[0]
    assert "get_screen_center_position()" in body
    assert "camera.global_position" not in body
