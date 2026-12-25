"""0.66: the Arena (game/tools/check_arena066.gd). Practice fights on a world of their own, made from
the real one and never saved: every ground (an open field, behind a palisade, woods, a copy of the
land round home, a bridge over a river) and every opponent (a band matched to your side, a wolf
pack, a boar, the restless dead, a band with a caster, the mirror match) built and fought to an
end; the mirror symmetric; the real world byte-identical after whole bouts (its save form, clock,
rng and log); no save or export of an arena's world written; the sliders' tuning on the arena's
world only; a bout ends with its summary. Again on the player's world (world14,
`FH_PLAYTEST_WORLD14`, else build/logs/phone/world14.json above the checkout) when it is here."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world14():
    env = os.environ.get("FH_PLAYTEST_WORLD14")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world14.json"
        if p.exists():
            return str(p)
    return ""


def test_arena066(tmp_path):
    w = _world14()
    args = ["--dir", str(tmp_path)] + (["--playtest", w] if w else [])
    code, out = tool("check_arena066", *args, timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out
