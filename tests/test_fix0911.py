"""0.91.1, five fixes from the designer's playtest (game/tools/check_fix0911.gd, an item a test):
everyone walks four ways; a forge nobody works at banks down (playtest: "I fed the forge with like a
week's worth of firewood and it went out in a matter of hours"); a building laid on trees clears
them as it goes up, and nothing is gathered under a standing building; cutting wood starts on a
full pack and piles what won't fit; carcasses rot by size, and a hunter of the Quiet, the Green or
a village of the woods buries the kill at once."""
import json

import pytest

from conftest import GAME, tool


@pytest.mark.parametrize("item", ["move", "forge", "trees", "firewood", "carcass"])
def test_fix0911(item):
    code, out = tool("check_fix0911", "--item", item, timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_fix0911_data():
    forge = next(s for s in json.loads((GAME / "data" / "structures" / "smithing.json").read_text())["structures"]
                 if s["id"] == "forge")
    assert 0 < forge["burns"]["banked_per_hour"] < forge["burns"]["fuel_per_hour"]
    procs = json.loads((GAME / "data" / "processes" / "gathering.json").read_text())["processes"]
    assert next(p for p in procs if p["id"] == "chop_firewood").get("piles_when_full") is True
    src = (GAME / "sim" / "systems" / "pathing.gd").read_text()
    assert "DIAGONAL_MODE_NEVER" in src
