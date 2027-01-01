"""0.46 learning (game/tools/check_learn046.gd): leanings from nature, learning by them, a
household's scarcity, lessons, gated skills and aims by want, spare hours to the focus."""
from conftest import tool


def test_learn046():
    # (1.6: ten years on seed 3 now ends with no healer living, so the check asks seed 5 too, as it was
    # written to: twice the longest scenario, which a busy machine can't do in 900 s)
    code, out = tool("check_learn046", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
