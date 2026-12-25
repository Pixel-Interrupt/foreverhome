"""0.57: animals, pens and storage (game/tools/check_herd057.gd): leading animals out of joined
pens into a new one (the player's world too), room in a pen and crowding, villagers penning new
animals and keeping each kind to its own pen and building more, cats that feed themselves on fish and meat and sleep in huts, a dog by its keeper,
naming, the quarry works' words, the workshop's pace, rabbits and deer as a number on the land
(no meat when snared out, crops eaten when left alone), the new clothes. And on the real screen
(game/tools/ui_herd057_check.gd): a pen's room, the workshop's bar, the fill bars, naming a cat."""
from conftest import ROOT, godot, tool

# The player's 0.56 world (day 138), where it is on the dev PC: the repo's build/logs, or a worktree's.
_WORLD = ("build", "logs", "phone", "world4.json")
PLAYTEST = next((p.joinpath(*_WORLD) for p in (ROOT, ROOT.parent.parent.parent) if p.joinpath(*_WORLD).exists()), ROOT.joinpath(*_WORLD))


def test_herd057():
    args = ["--playtest", str(PLAYTEST)] if PLAYTEST.exists() else []
    code, out = tool("check_herd057", *args, timeout=1200)
    assert code == 0 and "ALL PASS" in out, out


def test_herd057_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_herd057_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
