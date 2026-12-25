"""0.67 on the real screen (game/tools/ui_trip067_check.gd): Talk → Band shows the four trips and
where each could go; a raid set, the band's sheet; a timid villager's Talk sheet asks "Join my
band?" and the answer comes back no with its reason, a bold one's yes; the band's sheet lists them,
who minds home (the steadiest first, another chosen) and Set out with how many and the odds; tapped,
they follow and the stand-in minds home; out, Go home ends it; a volunteer's offer; Help's page."""
from conftest import godot


def test_ui_trip067(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_trip067_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
