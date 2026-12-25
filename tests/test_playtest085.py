"""0.85 playtest notes, the simulation's part (game/tools/check_playtest085.gd): hammers in tiers
speed building and households make and fetch them; a quarry works for anyone near it; a head sends a
reeve for dues; coin paid to far places goes to their purses; a band camped long enough founds a
village."""
from conftest import tool


def test_playtest085():
    code, out = tool("check_playtest085", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
