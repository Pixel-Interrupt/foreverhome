"""The player's night when their own AI lies them down in a break (game/tools/check_sleep074.gd).

It used to run whole inside the `sleep` command, in one frame (4.9 s on the phone). Now the minute
owes it (Sleep.owed) and runs it a slice a part (Sim.Minute part 4) before the rest of its acting.
Each scenario runs the same world the old way (Sleep.in_parts false), whole (Sim.run) and a part a
call (Sim.step_some, as the screen slices it) and holds the three digests equal. The player's world
(`FH_PLAYTEST_WORLD_SLEEP074`, else build/logs/phone/pull-1/world.json above the
checkout) is one of them; it skips without it."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_SLEEP074")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_sleep074():
    w = _world()
    code, out = tool("check_sleep074", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 4, out
