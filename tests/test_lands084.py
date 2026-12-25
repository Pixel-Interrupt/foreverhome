"""0.84 (lands): the player's own records follow them across the lands (game/tools/check_lands084.gd).

A built two-map world: something found on A is in the book on B (the line keeps the union, the
earlier day winning); B, never seen, starts blank but for where the player stands; A's explored map
is kept as the player's; A's history, fights and dead are listed on B with A's name; back on A, B's
finds are in the book and A's explored map is as it was left; a reload is identical (saved_at_utc
erased), and isn't brought onto the line again; a world of one map is untouched. Then the designer's
pulls (build/logs/phone/pull-* above the checkout: the newest world.json on 9,1, and the newest with
atlas.json and maps/0_1.json; or `FH_PLAYTEST_PULLS`, a folder holding them), skipped when absent:
brought onto the line once, the home map's history and obituaries shown while on 9,1, the book the
union of both lands, 9,1's explored map without the roads it was handed, a reload identical."""
import os

from conftest import tool


def test_lands084():
    pulls = os.environ.get("FH_PLAYTEST_PULLS", "")
    code, out = tool("check_lands084", *(["--pulls", pulls] if pulls else []), timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out


def test_lands084_wiring():
    """The line is warmed, the crossing keeps the digest, the screens read the other lands, the art is
    credited and the crossing screen shows only art used nowhere else."""
    from conftest import GAME, ROOT
    assert '"res://sim/systems/lands.gd"' in (GAME / "sim" / "core" / "lazy.gd").read_text()
    main = (GAME / "view" / "main.gd").read_text()
    assert "return LandsDigest.make(" in main and "LandsDigest.migrate(" in main
    assert "Lands.other_lands(" in (GAME / "view" / "history_screens.gd").read_text()
    credits = (ROOT / "CREDITS.md").read_text(encoding="utf-8")
    cross = (GAME / "view" / "crossing_screen.gd").read_text()
    for f in sorted((GAME / "art" / "lands").glob("*.png")):
        assert f"game/art/lands/" in credits
        assert f"res://art/lands/{f.name}" in cross, f.name
        for other in (GAME / "view").glob("*.gd"):
            if other.name != "crossing_screen.gd":
                assert f"art/lands/{f.name}" not in other.read_text(), f"{f.name} also on {other.name}"
