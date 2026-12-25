"""0.67 "Bands": formations and the fully automatic fight on the real screen, headless
(game/tools/ui_form067_check.gd): the Stance sheet's Formation row (six pictures) while the player
heads their village, none when someone else does; in a fight no d-pad, the formation button on the
fight's top row opening the six; the pad, a tap on the ground and a walk by hand move nobody in a
fight; not leading, the player is moved into their place with nothing pressed but Fight; a
villager's Talk shows the formation they follow; the Arena's setup has Your formation and the bout
fights in it."""
from conftest import GAME, godot


def test_form067_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_form067_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_the_fight_row_has_the_formation():
    # 0.80: the fight bar is gone; the formation button is on the fight's top row (hud.gd)
    src = (GAME / "view" / "hud.gd").read_text()
    assert "signal formation_pressed" in src and "func show_formation(defs, key: String)" in src
    main = (GAME / "view" / "main.gd").read_text()
    assert "hud.formation_pressed.connect(_open_formation)" in main
