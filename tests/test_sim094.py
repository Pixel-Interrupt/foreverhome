"""0.94, the designer's answers (sim): failed experiments wear off, a head's death asks the player,
far lands may repeat a kind, fishers', guards' and healers' own looks, walls turn raiders, a raider
going home is let go of a stand-off, and the cart goes down to fight (game/tools/check_sim094.gd).
The designer's world, when here (FH_PLAYTEST_WORLD094, else pull-1 above the
checkout), loads, runs a day and round-trips."""
import os
from pathlib import Path

from conftest import tool

ROOT = Path(__file__).resolve().parent.parent
WORLD = Path(os.environ.get("FH_PLAYTEST_WORLD094", ROOT.parent / "pull-1" / "world.json"))


def test_sim094():
    args = ["--playtest", str(WORLD)] if WORLD.exists() else []
    code, out = tool("check_sim094", *args, timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
