"""0.68: the knowledge model (game/tools/check_know068.gd, sim/systems/knowledge.gd): skills are
separate from knowledge. The designer's defaults are the data's (`recipe: "default"`, no plan);
an unknown recipe or building is refused everywhere (Work.check, the choosers, laying out a plan);
learning is recorded once (`learned_recipe` {key, how}); 0.36's plans are the same knowledge;
map people know their roles' recipes; lessons and the player's asking pass recipes on; taking a
thing apart (or a building down) may teach it, likelier with each try; a thing you can't make is
worth more to you; knowledge is saved and outlives a step back; nobody, in any tier or the day
step, makes what they don't know; the player's world (world17, `FH_PLAYTEST_WORLD17`, else
build/logs/phone/world17.json above the checkout) keeps every villager's work."""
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


def test_know068():
    w = _world17()
    code, out = tool("check_know068", *(["--playtest", w] if w else []), timeout=3000)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 14, out
