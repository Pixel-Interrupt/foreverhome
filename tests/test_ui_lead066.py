"""0.66 on the real screen (game/tools/ui_lead066_check.gd): refuse a band's demand, the band's
card opens with "Lead them out" (how many come, the odds), a band member's Talk sheet has it too;
tapped, the household follows and keeps near; Do → Here has Go home, which lets them go."""
from conftest import godot


def test_ui_lead066(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_lead066_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
