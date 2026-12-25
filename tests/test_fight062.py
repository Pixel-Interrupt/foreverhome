"""0.62: one side, and the house wakes (game/tools/check_fight062.gd). From the player's day-205
export: a raid party (raiders out for the same place) and a band (one camp) are one side
everywhere a fighter chooses or counts foes and allies, flagged hostile or not; a party turns
hostile together; whoever sees raiders at home or fights them shouts the house awake, the player
too; an ally who answers a call fights the friend's foes. The player's raid is rebuilt on a fresh
world, and again on the player's export (`FH_PLAYTEST_WORLD205`, else
build/logs/phone/export205.json above the checkout) when it is on this machine."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _export205():
    env = os.environ.get("FH_PLAYTEST_WORLD205")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "export205.json"
        if p.exists():
            return str(p)
    return ""


def test_fight062():
    w = _export205()
    args = ["--playtest", w] if w else []
    code, out = tool("check_fight062", *args, timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 10, out
