"""0.45, raids (game/tools/check_raid045.gd): from the player's day-130 bandit fight. A raider near
the store is hostile at once; an ally coming to a raider's side calls the household in; a fight
goes on while one of yours is beaten; your foe isn't of your side; a panic steadies (and the
spear comes out at arm's length); Wake and Rouse the house, woken folk facing it by their
stance, and a villager who sees raiders wakes the house; a band's camp in words, never
"group:270", and no staying with a band; how someone fights is known only to their friends;
the news names a band's dead by the band."""
from conftest import tool


def test_raid045():
    code, out = tool("check_raid045", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
