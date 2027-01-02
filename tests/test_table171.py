"""1.7.1 a varied table (game/tools/check_table171.gd, systems/comfort.gd): whoever expects more kinds of food has a helping
each of what they haven't had lately, near the player, out of sight, and in the day step, and whoever missed the home's last
feast holds their own; neither where the stores are short of the season's food, and the player's own plate is the player's."""
from conftest import tool


def test_table171():
    code, out = tool("check_table171", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
