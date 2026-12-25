"""0.50: the pressure of plenty (game/sim/systems/contagion.gd, vermin.gd, blight.gd): sickness
along real contact, kept apart and treated, winter, crowding, resistance, a swamped healer, the
frail; mice with the hoard, a granary, a stray cat taken in; blight on one crop among its like,
tending and rotation; a save round trip (game/tools/check_plague050.gd). Slow: an outbreak in a
far village of the player's day-6132 world, and twenty years skipped."""
import pytest

from conftest import tool

QUICK = ["sickness_goes_along_contact", "apart_and_treated_pass_on_less", "winter_is_worse_than_summer",
         "the_crowded_get_first_cases_more", "the_recovered_resist_a_while", "a_lone_healer_is_swamped",
         "the_frail_sink_faster", "a_household_keeps_its_sick_apart", "the_player_keeps_apart_and_away",
         "mice_grow_with_the_hoard", "a_stray_cat_comes_and_is_taken_in", "blight_takes_one_crop_more_than_a_mix",
         "tending_pulls_blight_and_rotation_turns", "it_all_round_trips_a_save"]


def test_plague050():
    code, out = tool("check_plague050", "--only", *QUICK, timeout=900)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow  # twenty days live in the player's day-6132 world: run with `run_tests.py --all` (CI does)
def test_plague050_far_village():
    code, out = tool("check_plague050", "--only", "an_outbreak_in_a_far_village", timeout=3600)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow  # twenty years in the day step
def test_plague050_years():
    code, out = tool("check_plague050", "--only", "a_skip_of_plenty_bites_but_goes_on", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
