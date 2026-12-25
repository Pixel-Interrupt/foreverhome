#!/usr/bin/env python3
"""Build game/audio from the open-licence sources listed in CREDITS.md (after 4hex's script).

Downloads each source once into a cache (default ~/.cache/4hex-audio, or AUDIO_CACHE),
then writes Ogg Vorbis files into game/audio/{music,ambience,sfx}:

- music is evened out to one loudness (MUSIC_LUFS), so no track jumps out of the mix;
  a track that ends on a hard loop point (a "loop" file, still loud in its last half
  second) gets a fade over its last few seconds instead of a cut;
- the forest ambience is made into a seamless loop by crossfading its end into its start;
- sound effects are folded to mono and peak-normalised (then trimmed per sound by GAIN).

Needs ffmpeg and curl. The Zhelanov sound pack is a .7z: `7z` on PATH or the py7zr
module (`uv pip install py7zr`) unpacks it.

    python3 scripts/make_audio.py            # fetch what's missing, rebuild everything
    python3 scripts/make_audio.py --check    # list sources and what each becomes
    python3 scripts/make_audio.py day_bards_tale night_rising_moon   # build just these
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import urllib.parse
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "audio"
CACHE = Path(os.environ.get("AUDIO_CACHE", Path.home() / ".cache" / "4hex-audio"))
UA = "Mozilla/5.0 (X11; Linux x86_64; rv:130.0) Gecko/20100101 Firefox/130.0"
OGA = "https://opengameart.org/sites/default/files/"

MUSIC_LUFS = -18.0
AMBIENCE_LUFS = -27.0
LOUD_TAIL_DB = -30.0  # a last half-second louder than this (vs the whole track) is a cut, not an ending
TAIL_FADE = 4.0

# Archives: cache name -> URL. A source path "zip:<name>/<member>" is a file inside one.
# The cache is shared with 4hex (same sound pack), so nothing is fetched twice.
ARCHIVES = {
    "sounds.7z": OGA + "freeeasyrpgstrategysounds.7z",
}
SND = "zip:sounds.7z/FreeEasyRPGSTRATEGYSounds/"

# out name, source (OGA file name or archive member). Grouped by when the game plays them.
MUSIC = {
    "title_town_theme": "TownTheme.mp3",                  # cynicmusic, CC0
    "day_peaceful_place": "Peaceful%20Place.ogg",         # Alexandr Zhelanov, CC-BY 3.0
    "day_lake_land": "Path%20to%20Lake%20Land.ogg",       # Alexandr Zhelanov, CC-BY 3.0
    "day_woodland": "Woodland%20Fantasy.mp3",             # Matthew Pablo, CC-BY 3.0
    "day_festival": "Enchanted%20Festival.mp3",           # Matthew Pablo, CC-BY 3.0
    "night_mystery_forest": "Mystery%20Forest.ogg",       # Alexandr Zhelanov, CC-BY 3.0
    "night_snowfall": "Snowfall_0.ogg",                   # Kistol, CC0
    "night_soliloquy": "Soliloquy_1.mp3",                 # Matthew Pablo, CC-BY 3.0
    "danger_dark_forest": "dark_forest.wav",              # Alexandr Zhelanov, CC-BY 4.0
    # 0.61: more of the same (playtest: "they're getting a little repetitive"), all CC0
    "day_bards_tale": "The_Bards_Tale.mp3",               # RandomMind, CC0
    "day_old_tower_inn": "The_Old_Tower_Inn.mp3",         # RandomMind, CC0
    "day_harvest_season": "harvestseason_2.mp3",          # RandomMind, CC0
    "day_exploration": "Exploration_0.mp3",               # RandomMind, CC0
    "day_minstrel_dance": "Minstrel_Dance_0.mp3",         # RandomMind, CC0
    "night_rising_moon": "Rising_Moon_0.mp3",             # RandomMind, CC0
    "night_lament": "Lament_for_a_Warriors_Soul_REUPLOAD.mp3",  # RandomMind, CC0
    "night_winged_forest": "the_winged_forest.mp3",       # Tsorthan Grove, CC0
    "night_field_of_dreams": "the_field_of_dreams.mp3",   # pauliuw, CC0
    "danger_forest_theme": "GameMusic_ForestTheme_24_0.mp3",  # cynicmusic, CC0
    "danger_medieval_battle": "battle_8.mp3",             # RandomMind, CC0
}
AMBIENCE = {
    "day": "Forest_Ambience.mp3",                         # TinyWorlds, CC0
    "night": "crickets-oneloop.mp3",                      # Wolfgang_, CC0
    "fire": "fire.wav",                                   # PagDev, CC0
}
SFX = {
    "click": SND + "Strategy/click.wav",
    "step_1": SND + "Steeps/Grass/Grass_steeps_1.wav",
    "step_2": SND + "Steeps/Grass/Grass_steeps_2.wav",
    "step_3": SND + "Steeps/Grass/Grass_steeps_3.wav",
    "made": SND + "Strategy/inventory_put.wav",
    "put": SND + "foley/item_put.wav",
    "take": SND + "foley/item_take.wav",
    "drink": SND + "foley/Liquide.wav",
    "eat": SND + "Strategy/inventory_pick.wav",
    "door": SND + "foley/Door.wav",
    "sheet_open": SND + "foley/Book_open.wav",
    "sheet_close": SND + "foley/Book_close.wav",
    "trade": SND + "foley/Trade.wav",
    "built": SND + "Strategy/upgrade_town.wav",
    "learned": SND + "Strategy/level_up.wav",
    "good": SND + "Strategy/good_ability.wav",
    "bad": SND + "Strategy/bad_ability.wav",
    "event": SND + "Strategy/event.wav",
    "message": SND + "Strategy/message.wav",
    "dawn": SND + "Strategy/new_day.wav",
    "hit_1": SND + "Battle/Battle_1.wav",
    "hit_2": SND + "Battle/Battle_2.wav",
    "hit_3": SND + "Battle/Battle_3.wav",
    "bite_1": SND + "Battle/Creep_Atack_1.wav",
    "bite_2": SND + "Battle/Creep_Atack_2.wav",
    "sling": SND + "Battle/Shoot_arhc_1.wav",
    "bolt": SND + "abilities/Fireball.wav",
    "cast": SND + "Strategy/magic_attack.wav",
    "death": SND + "death/Human_death_1.wav",
    "death_animal": SND + "death/creep_death_1.wav",
    "flee": SND + "Strategy/retreat.wav",
    "alarm": SND + "Strategy/before_battle.wav",
    "died": SND + "Strategy/defeat.wav",
}
# dB on top of peak normalisation: the busy, frequent sounds sit lower than the rare ones
GAIN = {"click": -10, "step_1": -14, "step_2": -14, "step_3": -14, "made": -6, "put": -6, "take": -6, "eat": -6, "drink": -6,
        "sheet_open": -9, "sheet_close": -9, "hit_1": -4, "hit_2": -4, "hit_3": -4, "bite_1": -4, "bite_2": -4, "message": -5,
        "event": -4, "dawn": -6, "door": -6}


def fetch(url: str, dest: Path) -> Path:
    if not dest.exists():
        dest.parent.mkdir(parents=True, exist_ok=True)
        tmp = dest.with_suffix(dest.suffix + ".part")
        subprocess.run(["curl", "-sSfL", "-A", UA, "-o", str(tmp), url], check=True)
        tmp.rename(dest)
    return dest


def unpack(name: str) -> Path:
    archive = fetch(ARCHIVES[name], CACHE / name)
    out = CACHE / (name + ".d")
    if out.exists():
        return out
    out.mkdir()
    if name.endswith(".zip"):
        with zipfile.ZipFile(archive) as z:
            for m in z.namelist():  # members by bare name: no path from the archive reaches the disk
                if not m.endswith("/"):
                    (out / Path(m).name).write_bytes(z.read(m))
    elif shutil.which("7z"):
        subprocess.run(["7z", "x", "-y", f"-o{out}", str(archive)], check=True, capture_output=True)
    else:
        import py7zr  # noqa: PLC0415 - only needed for the one .7z
        with py7zr.SevenZipFile(archive) as z:
            z.extractall(out)
    return out


def source(src: str) -> Path:
    if src.startswith("zip:"):
        name, member = src[4:].split("/", 1)
        base = unpack(name)
        p = base / member
        return p if p.exists() else base / Path(member).name
    return fetch(OGA + src, CACHE / urllib.parse.unquote(src))


def ff(*args: str) -> str:
    return subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", *args], capture_output=True, text=True, check=True).stderr


def probe(p: Path) -> float:
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(p)],
                                capture_output=True, text=True, check=True).stdout)


def loudness(p: Path, pre: str = "anull") -> float:
    """Integrated loudness in LUFS (ebur128: loudnorm measures the same but at 192 kHz, far slower)."""
    err = ff("-i", str(p), "-af", f"{pre},ebur128", "-f", "null", "-")
    summary = err[err.rindex("Summary:"):]
    return float(summary.split("I:")[1].split("LUFS")[0])


def tail_db(p: Path) -> float:
    """The last half second's level against the whole track's, in dB."""
    d = probe(p)
    last = ff("-sseof", "-0.5", "-i", str(p), "-af", "volumedetect", "-f", "null", "-")
    whole = ff("-i", str(p), "-af", "volumedetect", "-f", "null", "-")
    mean = lambda e: float(e.split("mean_volume:")[1].split("dB")[0])
    return mean(last) - mean(whole) if d > 1 else -99.0


def music(name: str, src: Path, lufs: float) -> None:
    d = probe(src)
    trim = "silenceremove=start_periods=1:start_threshold=-60dB"  # dead air at the head
    fade = f",afade=t=out:st={d - TAIL_FADE:.2f}:d={TAIL_FADE}" if tail_db(src) > LOUD_TAIL_DB else ""
    gain = lufs - loudness(src)
    ff("-i", str(src), "-af", f"{trim},afade=t=in:d=0.05{fade},volume={gain:.2f}dB,alimiter=limit=0.89:level=false",
       "-ar", "44100", "-ac", "2", "-c:a", "libvorbis", "-q:a", "1", str(OUT / "music" / f"{name}.ogg"))
    print(f"music     {name:28s} {d:5.0f}s gain {gain:+5.1f} dB{' + tail fade' if fade else ''}")


def ambience_loop(name: str, src: Path) -> None:
    d = probe(src)
    c = 4.0  # crossfade: the end fades into the start, so the loop point can't be heard
    gain = AMBIENCE_LUFS - loudness(src)
    graph = (f"[0]asplit=3[a][b][c];"
             f"[a]atrim={c}:{d - c:.3f},asetpts=PTS-STARTPTS[mid];"
             f"[b]atrim={d - c:.3f}:{d:.3f},asetpts=PTS-STARTPTS,afade=t=out:d={c}:curve=qsin[t];"
             f"[c]atrim=0:{c},asetpts=PTS-STARTPTS,afade=t=in:d={c}:curve=qsin[h];"
             f"[t][h]amix=inputs=2:normalize=0[x];[mid][x]concat=v=0:a=1,volume={gain:.2f}dB[out]")
    ff("-i", str(src), "-filter_complex", graph, "-map", "[out]", "-ar", "44100", "-ac", "2",
       "-c:a", "libvorbis", "-q:a", "2", str(OUT / "ambience" / f"{name}.ogg"))
    print(f"ambience  {name:28s} {d - c:5.0f}s loop")


def sfx(name: str, src: Path) -> None:
    peak = ff("-i", str(src), "-af", "volumedetect", "-f", "null", "-")
    mx = float(peak.split("max_volume:")[1].split("dB")[0])
    gain = -3.0 - mx + GAIN.get(name, 0)
    ff("-i", str(src), "-af", f"volume={gain:.2f}dB", "-ar", "44100", "-ac", "1", "-c:a", "libvorbis", "-q:a", "4",
       str(OUT / "sfx" / f"{name}.ogg"))
    print(f"sfx       {name:28s} {probe(src):5.1f}s")


def main() -> None:
    if "--check" in sys.argv:
        for group in (MUSIC, AMBIENCE, SFX):
            for k, v in group.items():
                print(f"{k:28s} <- {urllib.parse.unquote(v)}")
        return
    only = {a for a in sys.argv[1:] if not a.startswith("-")}
    unknown = only - set(MUSIC) - set(AMBIENCE) - set(SFX)
    if unknown:
        sys.exit(f"unknown: {', '.join(sorted(unknown))}")
    want = lambda k: not only or k in only  # names given: build just those (an encode isn't byte-identical twice)
    for sub in ("music", "ambience", "sfx"):
        (OUT / sub).mkdir(parents=True, exist_ok=True)
    for k, v in MUSIC.items():
        if want(k):
            music(k, source(v), MUSIC_LUFS)
    for k, v in AMBIENCE.items():
        if want(k):
            ambience_loop(k, source(v))
    for k, v in SFX.items():
        if want(k):
            sfx(k, source(v))


if __name__ == "__main__":
    main()
