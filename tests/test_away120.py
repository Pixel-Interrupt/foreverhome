"""1.2 head_kept_away, chest_kept_away, away_raids_told: someone away on another land is not dead
(the head stays theirs, the chest and bed wait), and the welcome-home card tells of raids and war
parties and who died in them (game/tools/check_away120.gd)."""
from conftest import tool


def test_away120():
    code, out = tool("check_away120", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
