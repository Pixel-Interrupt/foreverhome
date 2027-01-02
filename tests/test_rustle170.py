"""1.7 (bandits_take_animals; game/tools/check_rustle170.gd, systems/rustle.gd): robbers on the road take an animal
being driven to market, keep it at their camp or eat it, and the village counts it in what a caravan risks."""
from conftest import tool


def test_rustle170():
    code, out = tool("check_rustle170", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
