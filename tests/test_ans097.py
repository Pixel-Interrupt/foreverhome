"""0.97: the designer's answers of 2026-12-21 (game/tools/check_ans097.gd). Moving the burial
ground is labour: the head's move lays a plan (hours from the graves, the new ground kept) and
nothing moves until it is worked to its end, by the player from Do, by the household live, or in
a skip; a ground with an older full block moves whole, every grave into one block; the plan can be
called off by the head only; a reload mid-move goes on the same. Sung forest paths cost the
singer the path's rest and strain the land (the player and a villager alike); too worn, the song
is refused, laying as you walk stops (never felling instead), and a villager stops for the day.
An NPC head sends away one most of the village dislikes (never the liked or one with a quarrel or
two), rarely, and the player may be the one sent away, by the same days. The designer's world
(`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above the checkout; read only)
loads with the same invariants, a move is planned, reloaded, and worked there, and a day runs."""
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


def test_ans097():
    w = _world()
    code, out = tool("check_ans097", *(["--playtest", w] if w else []), timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out


def test_the_numbers_are_where_help_reads_them():
    help_text = (ROOT / "game/view/help.gd").read_text()
    assert "Graves.MOVE_BASE_HOURS" in help_text and "Graves.MOVE_GRAVE_HOURS" in help_text
    paths = (ROOT / "game/data/paths/paths.json").read_text()
    assert '"sung"' in paths
