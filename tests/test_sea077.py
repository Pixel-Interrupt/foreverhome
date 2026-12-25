"""0.77 Viking: boats. A longship and a coracle built; a crew aboard to the longship's three and no
more; a hold aboard; a heading that follows the water past a bend and a fork without running
aground, taking the branch nearest the heading and stopping where it can't choose; under a bridge;
over a ford; stopped at the map's edge; a band raiding by longship and landing, in the bubble and
away; saved and loaded mid-voyage (game/tools/check_sea077.gd). FH_PLAYTEST_WORLD adds a voyage
each way of the compass on that world."""
import os

from conftest import tool


def test_sea077():
    args = []
    world = os.environ.get("FH_PLAYTEST_WORLD", "")
    if world and os.path.exists(world):
        args += ["--playtest", world]
    code, out = tool("check_sea077", *args, timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
