"""0.95, Oaksinging (game/tools/check_oak095.gd): taught and gated; the stump song makes a young
tree; sung works graded, costing rest and straining the land; villagers sing stumps and arm
themselves, a no-iron covenant village too; every new map has a teacher; an older world's maps
each get one teacher once, also after a reload; the Oaksung Glaive takes both hands; the Oaksung
longbow is sung, shoots a tile further, and is ranked above the longbow; the designer's
world (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above the checkout, else
~/work/playtest1219) gets one teacher on each of its lands. And both save paths write the stamp.
0.95 (the designer, 2026-12-20): a sung work wants a living tree beside the singer, no poles; the
song takes the tree (forest floor, a young tree of the singer's to tend, withering if neglected);
villagers walk to a tree first in every tier; a reload mid-song goes on the same. The UI check:
the rows say "beside a living tree", the held card says the tree becomes a sapling to tend."""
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


def test_oak095():
    w = _world()
    code, out = tool("check_oak095", *(["--playtest", w] if w else []), timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 16, out


def test_both_saves_write_the_stamp():
    for f in ["game/sim/save/codec.gd", "game/sim/save/snapshot.gd"]:
        assert '"oak095": 1' in (ROOT / f).read_text(), f


def test_ui_oak095(tmp_path):
    from conftest import godot
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_oak095_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
