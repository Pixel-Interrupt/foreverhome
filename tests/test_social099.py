"""Social (game/tools/check_social099.gd): a day's chats with one person wear thin (full, half, a
quarter, then tired of talking until tomorrow), for villagers too; another household's chores done
for them (water, firewood, food, fodder put in their store as theirs, their fire fed) are a hand
lent, kept-for-you storing is not, and neighbours bring them; "Ask to be friends" shows the sim's
own chance; villages' needs steer lessons, villagers ask each other to teach, and friends ask the
player."""
from conftest import tool


def test_social099():
    code, out = tool("check_social099", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 17, out
