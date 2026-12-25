"""0.49: tier 3 (game/sim/systems/tier3.gd): villages far from the player live a day at a
time. Who goes and who never does, held people kept in tier 2, hysteresis both ways, a
trader, a raid and a friend's call at far villages, a reload mid-way, the walk to Brackenford,
an older world, a skip (game/tools/check_tier3.gd); and a far village's month."""
import pytest

from conftest import ROOT, tool

QUICK = ["far_villages_go_and_home_never_does", "held_people_stay_in_tier_2", "hysteresis_both_ways",
         "a_trader_calls_at_a_far_village", "a_raid_from_one_far_village_on_another",
         "a_friend_calls_from_a_far_village", "a_reload_mid_way_goes_on_the_same",
         "walking_to_brackenford_lifts_it_in_time", "an_older_world_drops_into_tier_3",
         "a_skip_takes_everyone_and_gives_them_back"]


def test_tier3():
    code, out = tool("check_tier3", "--fixtures", str(ROOT / "fixtures" / "saves"), "--only", *QUICK, timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow  # a month of game time: run with `run_tests.py --all` (CI does)
def test_tier3_month():
    code, out = tool("check_tier3", "--only", "a_far_village_lives_a_month", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
