"""0.72.1: one world's burial ground a tile east (game/tools/check_shunt0721.gd): on the player's
world the next palisade down the line was refused by the burial ground's touching rule; on load,
once, the newest block of graves moves a tile east with its dead, the palisade can be placed, the
invariants hold and a save and reload is stable. A fresh world and the fixtures are untouched.
The playtest's scenarios skip when its world file isn't here."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _playtest():
    env = os.environ.get("FH_PLAYTEST_WORLD0721")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_shunt0721():
    args = ["--fixtures", str(ROOT / "fixtures" / "saves")]
    if _playtest():
        args += ["--playtest", _playtest()]
    code, out = tool("check_shunt0721", *args, timeout=900)
    assert code == 0 and "ALL PASS" in out, out
