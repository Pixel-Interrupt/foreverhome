"""0.50 magic's price: casting strains the land of the place it is cast in, the land heals,
strained land makes casting dearer and unreliable, draws on bystanders, sours crops and
animals and raises the restless dead; anyone can tend it or raise standing stones, and a
household that knows casts less (game/tools/check_price050.gd)."""
import pytest

from conftest import tool


def test_price050():
    code, out = tool("check_price050", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow
def test_price050_century():
    # 0.85: a century skipped takes 3-4.5 h on the dev PC (load 2-3): the margin century ran out of its
    # 4 h at load 2.2-2.9 on int085. Not a regression (0.84.0 and 0.85 take the same over seed 11's
    # first 20 years, 616 s against 597 s): seed 11's villages grow from 8 to 40-70 people, ~2 s a
    # person-year in the day step. check_skip guards the rate a person-day instead of the total.
    code, out = tool("check_price050", "--slow", timeout=25200)
    assert code == 0 and "ALL PASS" in out, out
