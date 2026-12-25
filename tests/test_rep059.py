"""0.59: reputation (game/tools/check_rep059.gd): no meter, word of deeds carried as news. Events
already written (healing, building for another village, gifts, thefts, casting seen...) make a name
per person and kind of deed, which grows with repeated deeds and fades over a year or two; those
who saw it or were done it learn it first and it travels as news does. Hearsay sets a stranger's
first regard (within 40 either way, weighed by their village's bent); someone who knows you is
nudged a point or two. A bad name is shunned by strangers (no talk, no trade, the door shut, the
store watched), never attacked on hearsay. A healer heard of is asked from afar, and the sick walk
over to ask in person; a village short of hands sends for a helper. The player's day-172 world seeds
its names once from the log. And on the real screen (game/tools/ui_rep059_check.gd): the
Character sheet's "What people say of you", a village's board, a stranger's greeting, the help."""
from conftest import ROOT, godot, tool

# The player's 0.58 world (day 172), where it is on the dev PC: the repo's build/logs, or a worktree's.
_WORLD = ("build", "logs", "phone", "world8.json")
PLAYTEST = next((p.joinpath(*_WORLD) for p in (ROOT, ROOT.parent.parent.parent) if p.joinpath(*_WORLD).exists()), ROOT.joinpath(*_WORLD))


def test_rep059():
    args = ["--playtest", str(PLAYTEST)] if PLAYTEST.exists() else []
    code, out = tool("check_rep059", *args, timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


def test_rep059_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_rep059_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out


def test_rep059_data_is_words_only():
    """The player chose words only: no number of a reputation is shown on the screen."""
    text = (ROOT / "game" / "view" / "repute_text.gd").read_text()
    assert "%d" not in text.split("func place_lines")[0].split("func known_lines")[1]
