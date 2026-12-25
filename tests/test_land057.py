"""0.57: fields, plantings, bridges and paths (the player's playtest notes on 0.56): sowing from a
field sows that field; tending is offered only while it's wanted, and a round of it stops when
nothing beside wants it; one interval in every word; rain tends plantings as it tends crops;
cuttings take the berries, and the rounds left are counted as Work.check gives them; a field wants
cleared ground (grub out the bush); a timber bridge raised to stone, span and all; bridges over the
reeds at the water's edge; no path over the trees (paving as you walk fells and grubs first), and
old paths over trees cleared on load (game/tools/check_land057.gd, ui_land057_check.gd)."""
from conftest import ROOT, godot, tool

PLAYTEST = ROOT / "build" / "logs" / "phone" / "world4.json"


def test_land057():
    args = ["--playtest", str(PLAYTEST)] if PLAYTEST.exists() else []
    code, out = tool("check_land057", *args, timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_land057_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_land057_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
