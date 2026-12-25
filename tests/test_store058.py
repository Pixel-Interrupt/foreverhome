"""0.58: everything in its place (game/tools/check_store058.gd): craft buildings keep their own
materials (the forge its ore, charcoal, iron and poles; the workshop wool, flax and poles; the
loom, the infirmary, the granary's farm tools), a stone armoury keeps the arms by what they are
(blocks and tags, not ids), one order for putting anything away (the craft's store, then a
granary, cellar or storehouse, then the huts; food in the huts), every fetch and count reading
every store at home (the smith's iron, the granary's seed), the day step putting away by the
same rule, a few misplaced stacks tidied a day, the player's Put away where it belongs, the
words; the player's day-158 world settling in. And on the real screen
(game/tools/ui_store058_check.gd): the Put away row, the store's words, where things are kept."""
from conftest import ROOT, godot, tool

# The player's 0.56 world (day 158), where it is on the dev PC: the repo's build/logs, or a worktree's.
_WORLD = ("build", "logs", "phone", "world5.json")
PLAYTEST = next((p.joinpath(*_WORLD) for p in (ROOT, ROOT.parent.parent.parent) if p.joinpath(*_WORLD).exists()), ROOT.joinpath(*_WORLD))


def test_store058():
    args = ["--playtest", str(PLAYTEST)] if PLAYTEST.exists() else []
    code, out = tool("check_store058", *args, timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


def test_store058_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_store058_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
