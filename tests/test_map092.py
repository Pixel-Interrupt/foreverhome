"""0.92 (map092): every made map (a far land's too) has its core teachers (smithing, medicine,
magic, the forge's plan: Mapgen.core_needs), one village of five or six people comfortable or
better that lives through its first year, and wolf packs move as a pack and still hunt
(game/tools/check_map092.gd)."""
from conftest import tool


def test_map092():
    code, out = tool("check_map092", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out
