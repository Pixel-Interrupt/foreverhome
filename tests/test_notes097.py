"""0.97 playtest notes (game/tools/check_notes097.gd): a nap is light sleep; a village short of food
with wild food in season gathers and hunts before it buys; a tending in a drought says so; the
obituaries can show only the player's characters."""
from conftest import tool


def test_notes097():
    code, out = tool("check_notes097", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out
