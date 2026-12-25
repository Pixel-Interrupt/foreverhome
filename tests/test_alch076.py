"""Life's paths, omens and dreams, the Explorer's road, caches and maps (game/tools/check_alch076.gd).

Aims are steps on roads of two or three tiers (data/goals: `tier`, `next`, a fork where `next`
lists two): a villager goes straight on (a fork drawn by nature), the player chooses at a fork; a
later step is never offered fresh. Old worlds: an aim held is a road's first step, one reached
opens the next. Reaching a step gives a title, regard at home and boons on existing hooks (learning,
yield, pace, a need's rate, sight). At most one omen a day and only with an aim something on the
land could advance; a dream on waking now and then; beginner's luck, then a day's luck after a day
that advanced the aim. The player's squares come from the explored map; an explorer villager roams
and keeps their own. Caches placed once by the seed, away from places, found by standing by one.
Maps written (about here, or all) and read (squares and caches merged; the minimap's map grows);
explorer villagers draw one into the store and a housemate reads it. Saves round-trip. The player's
world (`FH_PLAYTEST_WORLD_ALCH076`, else build/logs/phone/pull-1/world.json above
the checkout): old aims map onto their roads, and what the new parts cost there."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_ALCH076")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_alch076():
    w = _world()
    code, out = tool("check_alch076", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out
