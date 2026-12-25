"""The map's art: the CC0 sheets, the table that says which tile is what, and the
generated fallback for anything it doesn't know (game/tools/check_art.gd)."""
from conftest import GAME, tool


def test_art():
    code, out = tool("check_art", timeout=300)
    assert code == 0 and "ALL PASS" in out, out


def test_the_sheets_come_with_their_licences():
    tiles = GAME / "art" / "tiles"
    for sheet in ("roguelike", "people"):  # the land; the folk (0.24). The animals are drawn in code (0.26)
        assert (tiles / f"{sheet}.png").is_file()
        assert (tiles / f"{sheet}.png.import").is_file(), "the phone build needs the import file"
        assert "Creative Commons Zero" in (tiles / f"LICENSE-{sheet}.txt").read_text()
