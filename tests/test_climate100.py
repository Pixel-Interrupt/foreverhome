"""1.0 (climate_rows): climate by world-map row (game/tools/check_climate100.gd; sim/systems/climate.gd,
sim/systems/weather.gd): five-row worlds, cold ends, an equatorial middle, temperate rows between that
run exactly as the weather did before; worlds of four rows keep theirs, with no equator."""
import json

from conftest import GAME, tool


def test_climate100():
    code, out = tool("check_climate100", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert out.count("PASS ") >= 8, out
    assert code == 0 and "ALL PASS" in out, out


def test_climate100_wiring():
    # temperate has no band entry: it is the climate as it was, the same table and the same draws
    cfg = json.loads((GAME / "data/config/world.json").read_text())["climate"]
    assert "temperate" not in cfg["bands"]
    assert set(cfg["bands"]) == {"cold", "equatorial"}
    weather = (GAME / "sim/systems/weather.gd").read_text()
    assert "Climate.temperature(world, defs)" in weather
    assert "Climate.band(world) != Climate.TEMPERATE" in weather
    # rows are read from the saved atlas, never assumed (the constant is only for a new world)
    for f in ("view/world_grid.gd", "view/new_world_screen.gd", "view/minimap.gd"):
        text = (GAME / f).read_text()
        assert 'Atlas.ROWS)) == 4' not in text and "row[clampi(at.y, 0, 3)]" not in text, f
