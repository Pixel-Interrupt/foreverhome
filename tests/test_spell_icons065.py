"""0.65: pictures for spells, stats and needs (game/tools/check_spell_icons065.gd): every spell in
the data has a bold picture of its own and the screen shows it; no two spell pictures look alike,
nor two stat pictures; every stat and need the rows ask for has one; a new spell with no picture
gets a bold one drawn by its type."""
from conftest import tool


def test_spell_icons065():
    code, out = tool("check_spell_icons065")
    assert code == 0 and "ALL PASS" in out, out
