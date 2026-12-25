"""0.65: the UI overhaul, phase 1 (game/tools/ui_ui065_check.gd), on the real screen, headless:
Do has no Now tab (Here, Craft, Cast, Build) and opens on Here the first time, then on the tab last
used; Here has no Pack row; Cast has no "The way on"; Craft's rows are compact ("Craft club", "1hr",
the club's stats as chips; the bow's ranged, damage and two hands) and a thumb high, held for their
card; losses read red and gains green; Build folds what can't be built in three; Rest shows the
rest bar with n/100 and "Relax for an hour", "Nap for two hours", "Sleep til rested", nothing under
them; times read 30min, 1hr, 1hr 30min, 2 days; every need chip has its picture."""
from conftest import godot


def test_ui065(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_ui065_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
