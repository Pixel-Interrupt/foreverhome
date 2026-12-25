"""A beast at home is the household's fight (0.72; playtest: "A boar wandered onto the homestead, I
attacked it and Orrin stood next to me and did nothing, he probably should have helped"): a grown
housemate comes to a boar the player fights in the yard, by their stance; the player comes to a
housemate's, and a housemate to a housemate's; a beast on the household's animals is theirs; a beast
nobody fights, a hunted rabbit, children, the badly hurt and those on Flee stay as they were; Help
says so (game/tools/check_help072.gd)."""
from conftest import tool


def test_help072():
    code, out = tool("check_help072", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
