"""0.68: coin pouches, equipment slots and the playtest's fixes (game/tools/check_gear068.gd): with no
pouch coin stays in the pack exactly as before (Put away's list against a copy of the 0.67 rule, the
villagers' and the hourly tier's putting away); with one, the coin in it and the pouch are never put
away, paying takes from it first; villagers, households and traders use them; they are made, priced
and drawn; the slots come from the data; cut hay goes quicker with a sickle and the long press names
every tool; the fire's row names its fuel; every lore by its own name; a meal of little pieces says
what each gives; a plan's materials go green; cats roam free of pens in every tier, and the
player's world (world17, `FH_PLAYTEST_WORLD17`, else build/logs/phone/world17.json above the
worktree) lets its penned cat out on load and goes on."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world17():
    env = os.environ.get("FH_PLAYTEST_WORLD17")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world17.json"
        if p.exists():
            return str(p)
    return ""


def test_gear068():
    w = _world17()
    code, out = tool("check_gear068", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
