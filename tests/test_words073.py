"""0.73 (playtest: "The oats is ripe": the oats ARE ripe): the crop messages agree with a crop
named in the plural."""
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), "..", "game")


def test_no_crop_message_hardcodes_is():
    for rel in ("view/main.gd", "view/chores.gd", "sim/systems/farming.gd"):
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            src = f.read()
        for m in re.finditer(r'"[^"\n]*%s is (ripe|growing)[^"\n]*"', src):
            raise AssertionError("%s: %s (use Farming.is_are)" % (rel, m.group(0)))
