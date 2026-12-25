"""0.78 Culture War (game/tools/check_culture078.gd): a village's draw from each of its parts, the
border creeping out and falling back, eating or letting be (an enclave), rebelling (a feud with no
regard lost) or yielding (a quarter; each stays or leaves, misfits leave), the player's choices both
ways round and the player's village taken in, the warning news, breaking away, the benefits (wolves
and camps kept out, settlers, traders, pacts, the land, renown), a save and a reload. Again on the
player's world for 30 days (`FH_PLAYTEST_WORLD078`, else the newest build/logs/phone/pull-*/world.json
above the checkout) when it is here."""
import os
from pathlib import Path

from conftest import GAME, ROOT, tool


def _playtest():
    env = os.environ.get("FH_PLAYTEST_WORLD078")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        if pulls:
            return str(pulls[-1])
    return ""


def test_culture078():
    w = _playtest()
    code, out = tool("check_culture078", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 20, out


def test_culture078_markup():
    """The hooks are where the design ties them in (a quarter led by its taker's head; wolves, camps,
    settlers, traders, pacts and the land read the border)."""
    sim = GAME / "sim" / "systems"
    assert 'ai.cw.get("of"' in (sim / "trouble.gd").read_text()
    assert "culture.gd\").hunters_kept(world, p)" in (sim / "animals.gd").read_text()
    assert "CW.inside(world, p)" in (sim / "groups.gd").read_text()
    assert "by_draw(" in (sim / "far.gd").read_text() and "trader_mult(world)" in (sim / "far.gd").read_text()
    assert "f[\"border\"]" in (sim / "pacts.gd").read_text()
    assert "\"res://sim/systems/culture.gd\"" in (GAME / "sim" / "core" / "lazy.gd").read_text()
