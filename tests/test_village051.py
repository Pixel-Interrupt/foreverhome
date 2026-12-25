"""0.51: the homestead is a village (game/tools/check_village051.gd): a new world's first place
is named from the data, a village can be renamed by its people, an older world is named on load
once, a world can be founded into another village and the player living there gets what a
homestead player got, and an heir may come from any household the player was bound to."""
from conftest import ROOT, tool


def test_village051():
    code, out = tool("check_village051", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
