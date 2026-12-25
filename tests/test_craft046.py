"""0.46 crafting (branch craft046): taking things apart, remedies brewed with Medicine, the rare
berries some bushes bear, and poison; villagers do all of it
(game/tools/check_craft046.gd)."""
from conftest import tool


def test_craft046():
    code, out = tool("check_craft046", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
