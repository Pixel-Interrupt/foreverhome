"""0.96: the burial ground shown and movable, and Oaksingers' forest paths
(game/tools/check_burial096.gd): a chosen ground gets its marker on its middle (never a grave's
slot); founding marks a ground already chosen; an older world's grounds are marked once on load
(stamp `mark096`, written by both save paths); the marker is no building; the head moves the
ground (the graves and the buried with it), a non-head and bad ground are refused in the sim, and
a reload goes on the same; an oaksinger lays a forest path through living woods by singing (no
wood, no covenant broken, forest floor), laid as you walk too; a non-singer still has to fell; a
villager oaksinger lays a planned way through the woods with no axe; a woods village with an
oaksinger may route its forest paths through the trees; the designer's world (`FH_PLAYTEST_WORLD`,
else the newest pull under build/logs/phone above the checkout) has a marker on every ground and
one ground moved by its head. The UI check: the reserved block drawn, the marker's sheet and its
move button (the two-tap ghost of the whole block), and the sung forest path rows."""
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


def test_burial096():
    w = _world()
    code, out = tool("check_burial096", *(["--playtest", w] if w else []), timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out


def test_both_saves_write_the_stamp():
    for f in ["game/sim/save/codec.gd", "game/sim/save/snapshot.gd"]:
        assert '"mark096": 1' in (ROOT / f).read_text(), f


def test_ui_burial096(tmp_path):
    from conftest import godot
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_burial096_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
