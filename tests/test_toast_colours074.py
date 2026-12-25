"""0.74 (playtest: "Notifications in red should be significant or bad, not just 'you turned on path
building as you walk'"): the toasts' colours keep their meaning (the rule is at hud.toast).

Palette.DANGER and Palette.HEARTH both read as red on the phone. Every toast-like call in the view
(hud.toast, toast_after, a sheet's or a minigame's say) is read from the source: one coloured either
way may not carry routine words (a toggle, "stopped", a pack that's full, an instruction), and HEARTH
stays rare (a new level, an arrival, a petition waiting)."""
import re

from conftest import GAME

CALL = re.compile(r"\b(toast|toast_after|say)\(")
REDS = ("Palette.DANGER", "Palette.HEARTH")
# Words that mark a routine line: never in red.
ROUTINE = [
    r"as (?:I|you) walk",
    r"^Stopped\b",
    r"^No more\b",
    r"^Took %d",
    r"^Took all",
    r"pack is full",
    r"^Pack full",
    r"^Laid out",
    r"^Called off",
    r"^You (?:start|stop|carry|take up)\b",
    r"^Tap (?:it|the|where)\b",
    r"Do → ",
    r"^Out on the",
    r"^Sown\b",
    r"^Tended\b",
]
HEARTH_MOST = 11   # (0.74: a new level, the arrivals, a petition, the next of the line; 0.94: coming into a new land)


def _calls():
    for path in sorted((GAME / "view").glob("*.gd")):
        src = path.read_text()
        for m in CALL.finditer(src):
            if src[max(0, m.start() - 5):m.start()].endswith("func "):
                continue
            i, depth, quote = m.end(), 1, None
            while depth and i < len(src):
                c = src[i]
                if quote:
                    if c == "\\":
                        i += 1
                    elif c == quote:
                        quote = None
                elif c in "\"'":
                    quote = c
                elif c == "(":
                    depth += 1
                elif c == ")":
                    depth -= 1
                i += 1
            line = src.count("\n", 0, m.start()) + 1
            yield f"{path.name}:{line}", src[m.end():i - 1]


def _literals(args: str):
    return re.findall(r'"((?:[^"\\]|\\.)*)"', args)


def test_reds_carry_no_routine_words():
    bad = []
    for where, args in _calls():
        if not any(r in args for r in REDS):
            continue
        for lit in _literals(args):
            for pat in ROUTINE:
                if re.search(pat, lit):
                    bad.append(f"{where}: {lit!r} ({pat})")
    assert not bad, "routine words in a red toast:\n" + "\n".join(bad)


def test_hearth_is_sparing():
    hearth = [where for where, args in _calls() if "Palette.HEARTH" in args]
    assert 0 < len(hearth) <= HEARTH_MOST, hearth


def test_the_pave_toggle_is_not_red():
    found = False
    for where, args in _calls():
        if "as you walk" in args and "Laying %s" in args:
            found = True
            assert not any(r in args for r in REDS), where
    assert found
