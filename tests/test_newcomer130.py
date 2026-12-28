"""1.3's newcomer fixes, sim side (game/tools/check_newcomer130.gd): sleeping until morning, the dream's
words by its clock, an aim done when reached, magic's price in plain words before the tap, and lists with
the serial comma; and no " and %d more" join left in the game's code."""
import re

from conftest import GAME, tool


def test_newcomer130():
    code, out = tool("check_newcomer130", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_no_and_more_without_the_serial_comma():
    """and_more_oxford: every "N more" goes through Words.and_more (sim/core/words.gd)."""
    bad = []
    pat = re.compile(r'''["'] and %d more''')
    for sub in ("sim", "view"):
        for path in sorted((GAME / sub).rglob("*.gd")):
            for i, line in enumerate(path.read_text().splitlines(), 1):
                if pat.search(line) and not line.lstrip().startswith("#"):
                    bad.append(f"{path.relative_to(GAME)}:{i}: {line.strip()[:120]}")
    assert not bad, "\n".join(bad)
