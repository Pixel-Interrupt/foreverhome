"""0.88, three playtest items: taking someone else's boat is theft (seen and unseen, a bold
witness comes at you, a timid one only thinks the less of you, your own or a free boat boards as
ever); the jerkins each have a reason (quilted warm, leather tough, studded toughest) and
villagers wear them sensibly; only a village's head opens its beds, store and well to travellers,
and NPC heads open and shut them by the village's ways, their nature and trouble
(game/tools/check_play088.gd)."""
from conftest import tool


def test_play088():
    code, out = tool("check_play088", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
