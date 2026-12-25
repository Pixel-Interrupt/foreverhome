"""0.83.2 playtest fixes (game/tools/check_camp0832.gd).

The band sleeps in a free bed of its camp (a lean-to nobody's, a band-mate's tent; never the
leader's or the player's own, nor a household's hut), as a night's claim under the roof's warmth;
one already of the band is asked for a hand, not to join again, and gives it while camped, then
goes back to the order; a camp's fire-maker with a full pack stays at camp instead of walking to the
woods and back; a raider seen off near the village raided is thanked (capped a raid; a plain fight
or far off, nothing; NPCs alike); the band eats from one another's packs and passes things between
them (never what is worn or held); Defensive strikes a foe within its weapon's reach without moving
and goes to a friend's help within 6 tiles (not 9); one of your own village out raiding is no foe of
yours. The designer's two pulls (build/logs/phone/pull-1 and -125927 above the
checkout, or `FH_PLAYTEST_PULLS`, a folder holding them) are skipped cleanly when absent."""
import os

from conftest import tool


def test_camp0832():
    pulls = os.environ.get("FH_PLAYTEST_PULLS", "")
    code, out = tool("check_camp0832", *(["--pulls", pulls] if pulls else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out
