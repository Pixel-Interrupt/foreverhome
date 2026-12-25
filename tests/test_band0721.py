"""Two band notes from the playtest of 0.72 (game/tools/check_band0721.gd).

Help me with what I'm doing, while leading a band, asks someone to join it: they are taken on at once
(following, in the formation), without breaking the band up; a sleeping housemate asked while a fight
is on wakes and comes in one step, and Rouse the house from a band's leader does the same; the band's
refusals still hold (the child, the badly hurt, one who'd run, one who thinks ill of you, a stranger
to a household's sally, a timid one for a raid, a sleeper with no fight on); an NPC leader takes one
on the same way. Band camps keep a berth from every village's footprint (palisades and fields too) by
the leader's nature: bold 16, steady 25, timid 35; a camp left too near moves off once; a raid from
the farther camp still arrives in its night; the player's world (`FH_PLAYTEST_WORLD_BAND0721`, else
build/logs/phone/pull-1/world.json above the checkout): its doorstep camp spot is too
near, a camp put there moves off, and a new band against the homestead camps at its berth."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_BAND0721")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_band0721():
    w = _world()
    code, out = tool("check_band0721", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out
