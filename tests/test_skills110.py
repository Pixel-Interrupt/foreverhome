"""1.1 social_minigame and every_skill_practicable (game/tools/check_skills110.gd): Social has a
practice game (and the dream may offer a Social lesson); every skill has a beginner's thing to do
that practises it and is of use, with what is at hand: a berry cordial for a new healer, smelting
for a new smith, ink for a new scribe, and so on for every skill."""
from conftest import tool


def test_skills110():
    code, out = tool("check_skills110", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
