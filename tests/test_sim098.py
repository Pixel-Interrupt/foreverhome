"""0.98 simulation items (game/tools/check_sim098.gd): a plan's materials are held for it and one
villager supplies each item; storms drench and villagers go in; empty villages wear faster; village
paths join edge to edge; the longship is a plan to learn."""
from conftest import tool


def test_sim098():
    code, out = tool("check_sim098", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 6, out
