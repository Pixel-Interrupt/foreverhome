"""0.45 the homestead: hospitality, help offers that name the job and the place (and their
flag and chore-board line), joined pens, villagers supplying plans, rain watering the fields,
and taking up a handcart with a full pack (game/tools/check_home045.gd)."""
from conftest import tool


def test_home045():
    code, out = tool("check_home045", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
