"""1.7 (pages_look_like_pages; the designer: "Don't make them buttons unless clicking them does an action. If clicking them
opens a page, rather than doing an action, use the Open Sheet type button"): every row in game/view whose press only
opens another page is drawn as one that goes somewhere (Sheet.nav, `"nav": true` on a compact row, or style_nav)."""
import re

from conftest import ROOT

VIEW = ROOT / "game" / "view"
OPENS = re.compile(r'"act": (func\(\): ?)?(_open_|_tapped_who)')


def _block(s: str, i: int) -> str:
    """The bracketed text starting at s[i], past strings and comments."""
    depth, quote, k = 0, False, i
    while k < len(s):
        ch = s[k]
        if quote:
            if ch == "\\":
                k += 1
            elif ch == '"':
                quote = False
        elif ch == '"':
            quote = True
        elif ch == "#":
            k = s.index("\n", k)
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
            if depth == 0:
                return s[i:k + 1]
        k += 1
    return s[i:]


def _wrong(s: str) -> list:
    out = []
    for m in re.finditer(r"sheet\.compact\(\{", s):
        b = _block(s, m.end() - 1)
        if OPENS.search(b) and '"nav": true' not in b:
            out.append(s[:m.start()].count("\n") + 1)
    for i, line in enumerate(s.split("\n"), 1):
        if re.search(r"sheet\.action\(.*func\(\): _open_", line):
            out.append(i)
    return out


def test_a_row_that_opens_a_page_looks_like_one():
    wrong = ["%s:%d" % (p.name, n) for p in sorted(VIEW.glob("*.gd")) for n in _wrong(p.read_text())]
    assert not wrong, 'these open a page and look like they do something (give them "nav": true, or sheet.nav): ' + ", ".join(wrong)


def test_the_check_sees_one():
    assert _wrong('x\nsheet.compact({"words": "A (b", "act": func(): _open_it(1)})') == [2]
    assert _wrong('sheet.compact({"nav": true, "act": func(): _open_it(1)})') == []
    assert _wrong('sheet.action("A", "", true, func(): _open_it())') == [1]
