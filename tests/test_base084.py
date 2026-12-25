"""0.84 (base): building for another village earns regard by your own share of the work
(game/tools/check_base084.gd; Building.hand, Kindness.built_for): the numbers (20 minutes a third,
a day's work ~10, the most 12), the designer's field-against-granary case, three hands on one
granary, materials brought counted at their worth (and another household's store not), a village
building for another (NPC parity) and nobody thanked for building at home, an upgrade raised for
them, graves and bridges and plans from before as before, the hands through a save; and the merged
children (babies084) against 0.83.3's graves: orphans never lie dead, and are taken in."""
from conftest import tool


def test_base084():
    code, out = tool("check_base084", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out
