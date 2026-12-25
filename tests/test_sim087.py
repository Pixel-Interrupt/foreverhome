"""0.87, the simulation half: lit ground at night (wolves and raiders shun it, lamps about home
make people feel safer), the revenge band, salt that cures meat and fish and NPCs that salt what
they raze, the chapel taken out of old saves, the herd's grain kept back, partners under one roof
having children sooner, and stone paths that skip non-buildings (game/tools/check_sim087.gd)."""
from conftest import tool


def test_sim087():
    code, out = tool("check_sim087", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
