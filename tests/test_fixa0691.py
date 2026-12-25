"""0.69.1's small fixes (game/tools/check_fixa0691.gd, ui_fixa0691_check.gd): a craft's toast counts
each grade when they come out mixed; the Trade sheet pins each side's load after the table; the
Arena's stance sheet shows the match's gear (the stance's weapon bright) and every page of the Arena
goes Back, only the setup leaving; a person's sheets show the workings on them and their gear; an
offer waits in Talk; a consequential choice takes a second tap; no toast over a lesson's game;
calligraphy's game on parchment; the camera keeps the character in the middle, black past the
land's edge; the rain is drawn ahead of the camera; blight's marks are dark brown."""
from conftest import ROOT, godot, tool


def test_fixa0691():
    code, out = tool("check_fixa0691", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_fixa0691_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fixa0691_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_fixa0691_markup():
    game = ROOT / "game"
    view = (game / "view" / "map_view.gd").read_text()
    # the camera never stops at the land's edge in play; 1.0 (vision_no_black): only a Vision's camera
    # is held inside its land, by `_keep_in`, and only with `keep_in` set (off unless a Vision sets it)
    start = view.index("func _keep_in()")
    end = view.index("\nfunc ", start + 1)
    outside = view[:start] + view[end:]
    assert "limit_right" not in outside and "limit_bottom" not in outside
    assert "var keep_in := false" in view
    menu = (game / "view" / "menu_panel.gd").read_text()
    assert "Answer the offer" not in menu   # a waiting offer is answered from Talk
    arena = (game / "view" / "arena_view.gd").read_text()
    assert "Back to the setup" not in arena and "Leave the Arena\"" not in arena   # one way about: Back, and Leave arena on the setup
    assert '"scene": "parchment"' in (game / "view" / "minigames.gd").read_text()
