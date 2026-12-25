"""0.73: what people have on and in hand, drawn on them, on the real screen
(game/tools/ui_vis073_check.gd): the player's figure changes with a spear and a shield, a staff for
Magic (no shield beside it), a jerkin, a cap, a cloak; a villager beside them by the same rules (a
bow for Ranged; asleep, nothing in hand); an enchanted shield is edged in its glow and lit at night;
an item with no look gets its layer's fallback, an unknown shape the layer's own; frames with
nothing changing make no figure and read no dress; the Arena draws its fighters dressed."""
from conftest import godot


def test_ui_vis073(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_vis073_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
