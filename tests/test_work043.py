"""0.43: sharing out the work (claims), help offers that mean something, asking a villager to
help, and the chore board's Now and Later with asking a housemate (game/tools/check_work043.gd)."""
from conftest import tool


def test_work043():
    code, out = tool("check_work043", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
