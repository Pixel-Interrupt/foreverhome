"""1.7 (prayer_by_god; game/tools/check_prayer170.gd, systems/worship.gd): whoever follows a god answers the call to
prayer, surer the more devoted, and first of all at a shrine of that god."""
from conftest import tool


def test_prayer170():
    code, out = tool("check_prayer170", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
