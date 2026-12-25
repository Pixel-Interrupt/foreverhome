"""0.75 Custom Stances: the player's stance cards (game/sim/systems/cards.gd), checked by
game/tools/check_stances075.gd: a preset written out as a card fights as the stance alone; the
opener, reactions (top first, a heal going to them unless only in reach), the close, the attack by
distance and the otherwise each act; the rest guard; the card over the formation; a card through a
save and a load; the commands and the Arena."""
from conftest import tool


def test_stances075():
    code, out = tool("check_stances075", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_combat_reads_the_card_before_the_formation():
    """The card wins over the formation: Combat skips Formations.round for a card."""
    from conftest import GAME
    src = (GAME / "sim" / "systems" / "combat.gd").read_text()
    assert "card.is_empty() and Lazy.l(FORMATIONS).round(" in src
