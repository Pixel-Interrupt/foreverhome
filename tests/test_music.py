"""Every track the game can play (Sound.POOLS) is built, imported and credited (0.61).

Pure file checks: no Godot needed."""
import importlib.util
import re

from conftest import GAME, ROOT

_spec = importlib.util.spec_from_file_location("make_audio", ROOT / "scripts" / "make_audio.py")
make_audio = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(make_audio)

LICENCES = ("CC0", "CC-BY")


def _pools() -> dict:
    src = (GAME / "view" / "sound.gd").read_text(encoding="utf-8")
    block = re.search(r"const POOLS := \{(.*?)\n\}", src, re.S)
    assert block, "Sound.POOLS not found in sound.gd"
    pools = {}
    for mood, names in re.findall(r'"(\w+)":\s*\[(.*?)\]', block.group(1), re.S):
        pools[mood] = re.findall(r'"(\w+)"', names)
    return pools


def _tracks() -> set:
    return {t for names in _pools().values() for t in names}


def test_pools_are_read():
    pools = _pools()
    for mood in ("title", "day", "night", "danger", "credits"):
        assert pools.get(mood), f"no tracks for {mood}"


def test_every_track_is_built_by_the_script():
    missing = _tracks() - set(make_audio.MUSIC)
    assert not missing, f"in POOLS but not in make_audio.MUSIC: {sorted(missing)}"


def test_every_track_is_an_imported_ogg_without_loop():
    music = GAME / "audio" / "music"
    for name in sorted(_tracks()):
        ogg = music / f"{name}.ogg"
        assert ogg.is_file() and ogg.stat().st_size > 0, f"{ogg} missing"
        imp = music / f"{name}.ogg.import"
        assert imp.is_file(), f"{imp} missing: run godot --headless --path game --import"
        text = imp.read_text(encoding="utf-8")
        assert 'importer="oggvorbisstr"' in text, imp
        assert "loop=false" in text, f"{imp}: music plays once, then a gap (Sound._start_track)"


def test_every_built_track_is_in_a_pool():
    idle = set(make_audio.MUSIC) - _tracks()
    assert not idle, f"built but never played: {sorted(idle)}"


def test_every_track_is_credited_with_its_licence():
    text = (ROOT / "CREDITS.md").read_text(encoding="utf-8").splitlines()

    def with_author(i: int) -> str:
        """The line, and the author's heading above it when it is a "- " entry under one."""
        if not text[i].startswith("-"):
            return text[i]
        head = next((text[j] for j in range(i - 1, -1, -1) if text[j].startswith("**")), "")
        return text[i] + " " + head

    for name in sorted(_tracks()):
        lines = [with_author(i) for i, ln in enumerate(text) if f"`{name}`" in ln or f"music/{name}.ogg" in ln]
        assert lines, f"{name} is not in CREDITS.md"
        assert any(lic in ln for ln in lines for lic in LICENCES), f"{name}: no licence on its CREDITS.md line"
        assert any("https://" in ln for ln in lines), f"{name}: no source page on its CREDITS.md line"


def test_the_script_notes_each_tracks_licence():
    src = (ROOT / "scripts" / "make_audio.py").read_text(encoding="utf-8")
    for name in make_audio.MUSIC:
        line = next(ln for ln in src.splitlines() if f'"{name}":' in ln)
        assert any(lic in line for lic in LICENCES), f"make_audio.py: {name} has no author/licence comment"
