"""0.95: a village whose covenant is against felling fetches its firewood, poles and timber from
outside its bounds (outside its influence where woods lie in reach), in every tier; and the player
takes their handcart and load back up after a fight, beside the pile or on stepping beside it
(game/tools/check_cov095.gd). The designer's world (`FH_PLAYTEST_WORLD`, else the newest pull)
loads, and Isolation's villagers fell nothing inside its bounds over a day."""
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
    home = Path.home() / "work" / "playtest1219" / "world.json"
    return str(home) if home.exists() else ""


def test_cov095():
    w = _world()
    code, out = tool("check_cov095", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out


def test_the_toasts_say_it():
    main = (ROOT / "game" / "view" / "main.gd").read_text()
    assert "Took the handcart back up." in main
    assert '"dropped_where"' in main and "step beside it to take it back" in main
    text = (ROOT / "game" / "view" / "event_text.gd").read_text()
    assert '"took_back"' in text and '"dropped_where"' in text
