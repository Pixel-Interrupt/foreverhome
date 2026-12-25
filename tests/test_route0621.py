"""0.62.1, a trader's road (game/tools/check_route0621.gd): no walk is planned further ahead than
`Roads.REACH`. Within it a route is the search it always was, tile for tile; "no way" is the same
answer as the whole search's; a long way is walked stage after stage to its end at about the whole
search's cost; the lie of the land patched as the ground changes is the lie read afresh. On the
player's world (`FH_PLAYTEST_WORLD14`, else build/logs/phone/world14.json above the checkout) the far
trader's departure and every hour of their road away hold a budget (they were ~2.4 s and up to
~0.64 s on the dev PC)."""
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


def test_route0621():
    w = _world14()
    args = ["--playtest", w] if w else []
    code, out = tool("check_route0621", *args, timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
