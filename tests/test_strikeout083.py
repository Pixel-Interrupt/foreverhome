"""0.83 Strike Out (game/tools/check_strikeout083.gd; sim/systems/strikeout.gd).

The player founds a village of their own where they sleep, far from any other, once it draws enough
(Culture's draw through the one shared code): what a bare camp, a founder's lot and an Exodus founding
draw, and the threshold between; asked once a day as they wake, "not yet" holding it a week; founding
(the map place, its head, home bonds, its area, whoever slept there joining, the old village's new head,
the partner left but able to follow); a trader calling; pacts both ways; a border; a save and load kept
exactly; the refusals; no draws on world.rng."""
from conftest import tool


def test_strikeout083():
    code, out = tool("check_strikeout083", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out
