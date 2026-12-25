"""0.72's simulation notes: an ask for help whose need has passed lapses with nothing owed (and
offers likewise); a sliding age penalty in a fight (slower blows, fewer HP past old age) so the
old fight for less rather than not at all; written plans taken apart for a small chance of the
paper back and never the ink, by the player and by villagers with spare copies
(game/tools/check_sim072.gd)."""
from conftest import tool


def test_sim072():
    code, out = tool("check_sim072", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
