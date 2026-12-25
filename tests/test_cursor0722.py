"""0.72.2 (playtest: "a billion notifications when I woke up at 02:15"): every place the
screen sets its event cursor to the log's end also takes in the purges behind it.

Waking set `_seen_events` to the end of the log after a night whose day turn had purged
old events, but left `_purged_seen` behind; the next frame took the purge off a cursor
that already allowed for it, and a thousand old events were shown again as new.
"""
import os
import re

MAIN = os.environ.get('MAIN_GD') or os.path.join(os.path.dirname(__file__), '..', 'game', 'view', 'main.gd')


def test_every_cursor_reset_takes_in_the_purges():
    with open(MAIN, encoding="utf-8") as f:
        lines = f.read().splitlines()
    resets = [i for i, l in enumerate(lines) if re.match(r"\s*_seen_events = world\.events\.size\(\)", l)]
    assert resets, "no cursor resets found"
    for i in resets:
        assert "_purged_seen = world.events_purged" in lines[i + 1], \
            "main.gd:%d sets the cursor without taking in the purges" % (i + 1)


def test_others_share_asks_go_to_the_bell_only():
    """0.73 (playtest: "bell only for the share notifications"): someone else asked to do their
    share is kept under the bell, not toasted; the player's own ask still toasts."""
    with open(MAIN, encoding="utf-8") as f:
        src = f.read()
    i = src.index('"asked_share":  # 0.50: pulling your weight')
    block = src[i:src.index("continue", i)]
    assert "hud.to_bell(EventText.told(ev, world, defs)" in block
    assert block.count("hud.toast(") == 1, "only the player's own ask toasts"
