"""0.98 on the screen (game/tools/ui_story098_check.gd): a person's story and an opened obituary open
with "Their mark" (a villager's and the player's, by one rule); Menu -> Obituaries has a search by
name (part of a name narrows, a name nobody had says so, the "Only your characters" filter still
works), and an opened obituary shows the family; a song's title, artist, and licence show at the
map's top left as it starts and fade; the menu has no "Wipe world (debug)". Under xvfb-run where
installed, else headless."""
import re
import shutil
import subprocess

from conftest import GAME, GODOT, ROOT, godot


def test_ui_story098(tmp_path):
    args = ["--script", "res://tools/ui_story098_check.gd", "--", "--world-dir", str(tmp_path), "--no-new-world"]
    if shutil.which("xvfb-run"):
        p = subprocess.run(["xvfb-run", "-a", GODOT, "--path", str(GAME), "--rendering-driver", "opengl3",
                            "--resolution", "411x888", "--fixed-fps", "60"] + args, capture_output=True, text=True, timeout=1500)
        code, out = p.returncode, p.stdout + p.stderr
    else:
        code, out = godot("--fixed-fps", "60", *args, timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out


def test_every_track_is_credited_as_credits_md_has_it():
    sound = (ROOT / "game/view/sound.gd").read_text()
    credits = (ROOT / "CREDITS.md").read_text()
    pools = sound[sound.index("const POOLS"):sound.index("const FIRST_TRACK")]
    tracks = set(re.findall(r'"((?:title|day|night|danger)_[a-z_]+)"', pools))
    table = sound[sound.index("const TRACKS"):]
    for t in tracks:
        m = re.search(r'"%s": \["([^"]+)", "([^"]+)", "([^"]+)"\]' % t, table)
        assert m, t
        title, artist, licence = m.groups()
        assert t in credits, t
        assert artist in credits, (t, artist)
        assert licence.split(" ")[0] in ("CC0", "CC-BY"), (t, licence)


def test_no_wipe_on_the_menu():
    menu = (ROOT / "game/view/menu_panel.gd").read_text()
    assert 'UI.button("Wipe' not in menu
    assert "wipe_pressed" not in (ROOT / "game/view/main.gd").read_text()
