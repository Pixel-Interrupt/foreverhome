"""0.54: textiles (game/tools/check_cloth054.gd): sheep kept like goats (fed, bred, bartered,
slaughtered) and shorn once a year in summer, the fleece growing back; flax sown and pulled, kept
to a field and only while short and no food crop could be sown; a drop spindle whittled from a
pole and needed to spin; a plan-gated loom Eastmere knows and has standing, studied, taught or
read; the whole chain to peasant clothes and a wool cloak; villagers short of a cloak spin, weave
and sew in the bubble, the hourly tier and the day step; a loom raised when there's spun yarn to
weave; worths and traders; saves; older worlds gain Eastmere's flock, its loom and the feral sheep
once. And on the real screen (game/tools/ui_cloth054_check.gd): the Do rows and the sheep drawn."""
from conftest import ROOT, godot, tool


def test_cloth054():
    code, out = tool("check_cloth054", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_cloth054_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_cloth054_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
