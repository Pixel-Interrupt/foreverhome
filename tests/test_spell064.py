"""0.64: counterspells and auras (game/tools/check_spell064.gd): Unweave turning a hostile cast in a
fight (paid in full, by the magic between them, no cascade, the player by stance and a switch),
Dispel (wards, auras, glows, lights, Keep, a calming; a thrall's binding; the enchantments' hook),
Lay to rest (the undead down, the land eased), the auras Bulwark, Steadfast and Dread (held, paid
by the hour, the land strained by the hour, dropped asleep or spent; armour, nerve, breaks, wild
beasts), villagers holding them by nature in a fight, the hermit teaching them past a magic
minimum, Lay to rest from ruins only, band casters against casting villages, the clash, a save."""
from conftest import tool


def test_spell064():
    code, out = tool("check_spell064", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
