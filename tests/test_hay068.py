"""0.68: sown hay grass in pens (game/tools/check_hay068.gd): meadow fescue, its seed gathered on a
meadow and sown only inside a pen in spring or autumn; it comes up after its growing days (winter's
don't count) and spreads over a year through the pen and never past it; hay is cut from it; the
ground survives a reload and goes on the same; the live day's turn grows it; a villager household
sows its pens (the bubble, the hourly tier, the day step), never the player's; old worlds load. Again
on the player's world (world17, `FH_PLAYTEST_WORLD17`, else build/logs/phone/world17.json above the
checkout) when it is here."""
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


def test_hay068():
    w = _world17()
    args = ["--fixtures", str(ROOT / "fixtures" / "saves")] + (["--playtest", w] if w else [])
    code, out = tool("check_hay068", *args, timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 10, out
