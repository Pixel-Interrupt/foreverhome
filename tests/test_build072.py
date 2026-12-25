"""Piles tidied away and the stone watchtower (0.72): a pile left lying half a day is carried into
its place's stores by visitors (never pocketed, the household thankful) and by the household in
every tier, the player by the same commands; the stone watchtower in the data with its plan,
better than the timber one at every warning, raised from it in place, chosen first, never built
beside its kin, and drawn (game/tools/check_build072.gd)."""
from conftest import tool


def test_build072():
    code, out = tool("check_build072", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
