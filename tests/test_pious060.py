"""0.60: the pious, and every bent its place (game/tools/check_pious060.gd): faith is a theme
(the devout trait, the aim to keep the faith, the day of prayer kept lately); a village keeps one
day in seven; its faithful walk to the best god shrine (the chapel taken out in 0.87) and keep it together, near the player, away, in tier
3 and in the day step; it gives belonging without friends, regard between them, a tie to home, and
fades; the player prays alone and joins in; a village of faith raises a god's shrine; word of it gets
about; nothing draws world.rng or runs at night; it saves and loads; old worlds load. And the other
bents' own: the woods live on less, stone and iron make finer gear."""
from conftest import ROOT, godot, tool


def test_pious060():
    code, out = tool("check_pious060", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out


def test_pious060_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_pious060_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
