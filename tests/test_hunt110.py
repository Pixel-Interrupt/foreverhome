"""1.1 Hunting & Foraging, pieces 2-4 (hf_tracks, hf_fish_traps, hf_nets): tracks toward the
nearest game, fish traps on the snares' rules, and nets that bring more fish a round
(game/tools/check_hunt110.gd)."""
from conftest import tool


def test_hunt110():
    code, out = tool("check_hunt110", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
