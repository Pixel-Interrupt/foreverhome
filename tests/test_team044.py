"""0.44, fighting together (game/tools/check_team044.gd): with allies about, Aggressive waits
for an ally against a group, Protect stands between the foe and the hurt (and the fight's
record says so), a shooter steps behind a friend, the hurt fall back toward their side, the
side focuses its blows (Subdue spreads out), a band works together too, the player counts as
one of the side, a fight saved mid-way goes on the same, a lone fighter is untouched, and a
household with 0.42's kit rarely loses anyone to a band of three."""
from conftest import tool


def test_team044():
    code, out = tool("check_team044", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
