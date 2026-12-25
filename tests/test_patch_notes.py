"""No patch notes in the game (game/tools/check_patch_notes.gd): Help has no release-notes
topic, and no Help page or shown definition note carries a release tag, a playtest's words or
a file of the code (the data's notes are read through view/plain_notes.gd)."""
from conftest import tool


def test_no_patch_notes_in_the_game():
    code, out = tool("check_patch_notes", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
