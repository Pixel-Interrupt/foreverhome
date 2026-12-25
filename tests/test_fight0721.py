"""A band fights as a band (0.72.2; playtest: "last fight was weird, half the band didn't
participate"): a band of nine at its camp, refused, against the player's household of archers and
a firebolt caster led out to it: every fit one of the band within reach comes at once with no roll
on regard, nobody is called an oath-breaker (not the badly hurt, not those out of reach, not anyone
there), nobody of the band covers the household's people as friends, those who come close in and
strike, and the band's nerve still breaks under its losses. Unflagged, a band and a household that
go for each other are two sides; a refused band never waits in a shield wall; one beaten by day is
still a foe; a housemate always comes, a friend from elsewhere by a roll on regard
(game/tools/check_fight0721.gd)."""
from conftest import tool


def test_fight0721():
    code, out = tool("check_fight0721", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 5, out
