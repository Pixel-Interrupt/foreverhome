"""0.93 (vil093, cute villages): on a made map each village kind sits on what it wants nearby
(smiths rock and ore, traders and fishers a bank, weavers reeds, hunters deep forest, farmers and
herders open country), is laid out by its look (a small green everywhere, the big bare yard only
for smiths, hunters' trees kept, a landing by the water), grows in its style over a skipped year,
NPC founders weigh sites by the village they'd make, and the Strike Out card says what a spot
suits (game/tools/check_vil093.gd)."""
from conftest import tool


def test_vil093():
    code, out = tool("check_vil093", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out
