"""0.86 "Hollow": hollow magic's taint on the land (builds, fades), the descent (the unwilling leave,
the willing stay, acceptance spreads by regard), the tithe, ash crops, the art's new name on the
screen, and older worlds unchanged (game/tools/check_hollow086.gd); plus a scan of the screens' and
the data's own words for the old name."""
import json
import re
from pathlib import Path

from conftest import tool

GAME = Path(__file__).resolve().parent.parent / "game"
OLD = re.compile(r"\b(dark (art|arts|magic|path|caster|spells?)|darker way|works? dark magic)\b", re.I)
STRING = re.compile(r'"(?:[^"\\]|\\.)*"')
SKIP = {"changelog.gd", "credits_screen.gd", "sound.gd"}


def _code_strings(path):
    for n, line in enumerate(path.read_text().splitlines(), 1):
        if line.lstrip().startswith("#"):
            continue
        cut, inq, esc = len(line), False, False
        for i, ch in enumerate(line):   # the code before a trailing comment
            if inq:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    inq = False
            elif ch == '"':
                inq = True
            elif ch == "#":
                cut = i
                break
        for m in STRING.finditer(line[:cut]):
            yield n, m.group(0)


def test_no_player_facing_dark_in_code():
    bad = []
    files = [p for p in (GAME / "view").glob("*.gd") if p.name not in SKIP] + list((GAME / "sim").rglob("*.gd"))
    for p in files:
        for n, s in _code_strings(p):
            if OLD.search(s):
                bad.append(f"{p.relative_to(GAME)}:{n}: {s[:120]}")
    assert not bad, "\n".join(bad)


def test_no_player_facing_dark_in_data():
    bad = []

    def walk(v, where):
        if isinstance(v, dict):
            for k, x in v.items():
                walk(x, f"{where}.{k}")
        elif isinstance(v, list):
            for i, x in enumerate(v):
                walk(x, f"{where}[{i}]")
        elif isinstance(v, str) and OLD.search(v):
            bad.append(f"{where}: {v[:120]}")

    for p in (GAME / "data").rglob("*.json"):
        walk(json.loads(p.read_text()), str(p.relative_to(GAME)))
    assert not bad, "\n".join(bad)


def test_hollow086():
    code, out = tool("check_hollow086", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
