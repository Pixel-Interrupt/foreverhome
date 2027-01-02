"""0.97: every place is a village (game/tools/check_village097.gd): no shown text says
"homestead" (the title and credits, every Help page, event sentences, life stories, news, the
away card, and the history's title, on a fresh world, a made one, and the designer's newest world
(`FH_PLAYTEST_WORLD`, else the newest pull)); a starting place with no name of its own is named
once, in its culture's style, by a hash (no draw on the world's rng), and keeps it across a reload;
a placeholder name is named on load, once."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        if pulls:
            return str(pulls[-1])
    return ""


def test_village097():
    w = _world()
    env = dict(os.environ)
    if w:
        os.environ["FH_PLAYTEST_WORLD"] = w
    try:
        code, out = tool("check_village097", timeout=1500)
    finally:
        os.environ.clear()
        os.environ.update(env)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out


def test_the_game_is_a_village_simulator():
    """1.7 (the designer: "we need to rebrand as a medieval village simulator, nothing left of homesteading"):
    what the game says it is, in the README and in What's new."""
    readme = (ROOT / "README.md").read_text()
    assert "medieval village simulator" in readme
    for f in ["README.md", "docs/STYLE.md", ".env.example", "game/view/changelog.gd", "game/view/help.gd", "game/view/title_screen.gd", "game/view/credits_screen.gd"]:
        assert "homestead" not in (ROOT / f).read_text().lower(), f
