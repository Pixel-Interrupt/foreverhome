"""1.4: an artist's picture stands in for the game's own (game/tools/check_assets140.gd)."""
from conftest import GAME, tool


def test_assets140():
    code, out = tool("check_assets140", timeout=300)
    assert code == 0 and "ALL PASS" in out, out


def test_every_made_picture_has_its_row():
    import json
    rows = json.loads((GAME / "art" / "made" / "index.json").read_text())
    have = {p.relative_to(GAME / "art" / "made").as_posix() for p in (GAME / "art" / "made").rglob("*.png")}
    named = {"/".join([i.split(":")[0], ".".join(i.split(":")[1:]) + ".png"]) for i in rows}
    assert have == named, sorted(have ^ named)


def test_the_phone_build_carries_the_rows():
    line = next(x for x in (GAME / "export_presets.cfg").read_text().splitlines() if x.startswith("include_filter="))
    assert "art/made/*.json" in line and "art/*.json" in line, line


def test_every_picture_says_who_made_it():
    """Every PNG the game ships is named by a row of art/sources.json (the first that matches), and every
    maker there, and their work, is in CREDITS.md."""
    import fnmatch
    import json
    rows = json.loads((GAME / "art" / "sources.json").read_text())
    makers = json.loads((GAME / "art" / "makers.json").read_text())
    credits = (GAME.parent / "CREDITS.md").read_text()
    files = [p.relative_to(GAME).as_posix() for d in ("art", "icons") for p in (GAME / d).rglob("*.png")] + ["icon.png"]
    used = set()
    for f in files:
        if f.startswith("art/made/"):
            continue   # (index.json's rows)
        hit = next((i for i, r in enumerate(rows) if fnmatch.fnmatchcase(f, r["files"])), None)
        assert hit is not None, f"{f}: nothing says who made it (game/art/sources.json)"
        used.add(hit)
    assert used == set(range(len(rows))), [rows[i]["files"] for i in set(range(len(rows))) - used]
    for r in rows:
        assert r["by"] in makers and r["band"] in ("human", "ai", "adapted") and r["licence"], r
        if r["by"] != "foreverhome":
            assert r["work"].split(" Background")[0] in credits, f"CREDITS.md doesn't name {r['work']}"
        if r["band"] == "adapted" and r["files"].startswith("art/icons/"):
            assert r["files"].split("/")[-1] in credits, f"CREDITS.md calls {r['files']} ours"


def test_the_list_of_assets(tmp_path):
    """tools/export_assets.gd: a picture for every id, no id twice, a band and a maker for each."""
    import json
    code, out = tool("export_assets", "--out", str(tmp_path), timeout=300)
    assert code == 0, out
    reg = json.loads((tmp_path / "registry.json").read_text())
    ids = [a["id"] for a in reg["assets"]]
    assert len(ids) == len(set(ids)) and len(ids) > 750
    for i in ("winter:grass:0", "structure:hut:winter", "structure:hut:unlit", "structure:glow_lantern:unlit"):
        assert i in ids, i
    scenes = json.loads((tmp_path / "scenes.json").read_text())
    assert {s["id"] for s in scenes if s["winter"]} == {s["id"] + "_winter" for s in scenes if not s["winter"]}
    for s in scenes:
        used = set(s["tiles"]) | {p["id"] for p in s["sprites"] if "id" in p}
        assert used <= set(ids), (s["id"], sorted(used - set(ids)))
        assert not any(i.startswith("terrain:" if s["winter"] else "winter:") for i in used), s["id"]
    for a in reg["assets"]:
        assert a["parts"] and all(p.get("by") in reg["makers"] for p in a["parts"]), a
        assert not a["slot"] or (tmp_path / a["img"]).is_file(), a
