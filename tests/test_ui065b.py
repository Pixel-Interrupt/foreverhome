"""0.65: the UI overhaul, phase 2 (game/tools/ui_ui065b_check.gd), on the real screen, headless: Cast's
rows compact, the price a red chip and what a spell does green ("Warmth +12°C 4hr", "Absorb 2 damage
6 rounds"), what can't be cast under "Can't cast right now", the aura held with Drop beside it, an
enchanting with the thing's picture; the Pack's Equipped (closed at first) and Carried (always open), nothing
equipped in Carried, Unequip keeping the piece carried and the place bare, Equip wearing or holding
it; a fight hiding the top bar but Menu and the strip, the d-pad and the Do row, and bringing them
back; and a sample of the other sheets (Rest's gains, the Food sheet's bar, Skills' rule behind a
tap, a plan's compact row with × to cancel)."""
from conftest import godot


def test_ui065b(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_ui065b_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
