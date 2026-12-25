"""0.84 (roof): the hut's ridge options behind one constant (TileArt.ROOF_LOOK / ROOF_LOOKS): each
composes at the hut's size, changes only its ridge, stands clear of the path's brown, and has its
own snow in winter (game/tools/check_roof084.gd); the mockups draw (game/tools/mock_roof084.gd)."""
from conftest import tool


def test_roof084():
    code, out = tool("check_roof084", timeout=300)
    assert code == 0 and "ALL PASS" in out, out


def test_roof084_mockups(tmp_path):
    code, out = tool("mock_roof084", "--out", str(tmp_path), timeout=300)
    assert code == 0, out
    for name in ["roof_now", "roof_A", "roof_B", "roof_C", "roof_mockups"]:
        assert (tmp_path / f"{name}.png").stat().st_size > 1000, out
