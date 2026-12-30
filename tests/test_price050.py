"""0.50 magic's price: casting strains the land of the place it is cast in, the land heals,
strained land makes casting dearer and unreliable, draws on bystanders, sours crops and
animals and raises the restless dead; anyone can tend it or raise standing stones, and a
household that knows casts less (game/tools/check_price050.gd)."""
from conftest import tool


def test_price050():
    code, out = tool("check_price050", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
