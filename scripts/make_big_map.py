#!/usr/bin/env python3
"""0.52 investigation (branch mapsize052): a bigger map for measuring, never for shipping.

Tiles the slice map KX x KY times, mirroring every other copy (in x, and in y) so the seams
match tile for tile: the east road meets its own mirror image, the south track likewise, and
no copy is cut off from the rest. Every copy brings its places (renamed: "Upper Brackenford"),
structures, people (ids suffixed), bonds, opinions among themselves, stores and kept animals.
The player's own opinions and bonds, the passer-by, the gates and the spawn stay with the
first copy. Writes terrain.txt and map.json into OUT_DIR/slice_region (point a scratch copy
of game/ at it: its data/maps/slice_region is replaced).

    python3 scripts/make_big_map.py KX KY OUT_DIR [--bare]

--bare: the copies bring their places only (terrain and named areas, nobody living there and
nothing built), for a world that is to be grown into them: an existing world loaded on the
map gains the places (World.populate_new_places) and scripts/clone_villages052.py fills them.

Measurement only: the map a world plays on is the real slice map (make_slice_map.py).
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "game" / "data" / "maps" / "slice_region"
PREFIX = ["", "Upper", "Nether", "Over", "Little", "Great", "Old", "New", "High", "Low",
          "Far", "North", "South", "West", "East", "Middle", "Long", "Broad", "Cold", "Green",
          "Black", "White", "Red", "Kings", "Bishops", "Monks", "Abbots", "Market", "Church",
          "Stony", "Wood", "Moor"]


def footprints():
    out = {}
    for path in sorted((ROOT / "game" / "data" / "structures").glob("*.json")):
        for d in json.loads(path.read_text())["structures"]:
            out[d["id"]] = d["footprint"]
    return out


def main():
    kx, ky, out_dir = int(sys.argv[1]), int(sys.argv[2]), Path(sys.argv[3])
    bare = "--bare" in sys.argv[4:]
    rows = (SRC / "terrain.txt").read_text().splitlines()
    meta = json.loads((SRC / "map.json").read_text())
    m = meta["map"]
    w, h = m["size"]
    fp = footprints()

    # terrain
    out_rows = []
    for cy in range(ky):
        block = rows if cy % 2 == 0 else rows[::-1]
        for r in block:
            line = ""
            for cx in range(kx):
                line += r if cx % 2 == 0 else r[::-1]
            out_rows.append(line)

    def tile(p, cx, cy):
        x, y = p
        if cx % 2:
            x = w - 1 - x
        if cy % 2:
            y = h - 1 - y
        return [x + cx * w, y + cy * h]

    def rect(pos, size, cx, cy):   # top-left of a w x h box after mirroring
        x, y = pos
        if cx % 2:
            x = w - x - size[0]
        if cy % 2:
            y = h - y - size[1]
        return [x + cx * w, y + cy * h]

    st_at = {tuple(s["pos"]): s for s in m["structures"]}
    out = dict(m)
    out["size"] = [w * kx, h * ky]
    for k in ("structures", "places", "people", "bonds", "opinions", "stores", "livestock"):
        out[k] = []
    n = 0
    person_ids = {p["id"] for p in m["people"]}
    place_ids = {p["id"] for p in m["places"]}
    for cy in range(ky):
        for cx in range(kx):
            first = n == 0
            suf = "" if first else "_%d" % n
            pre = PREFIX[n]

            def rid(i):
                return i + suf if (i in person_ids or i in place_ids) else i

            for s in m["structures"]:
                if bare and not first:
                    break
                s2 = dict(s)
                s2["pos"] = rect(s["pos"], fp[s["type"]], cx, cy)
                out["structures"].append(s2)
            for p in m["places"]:
                p2 = dict(p)
                p2["id"] = rid(p["id"])
                a = p["area"]
                p2["area"] = rect(a[:2], a[2:], cx, cy) + a[2:]
                if not first:
                    lab = p["label"]
                    if lab.startswith("The "):
                        p2["label"] = "The %s %s" % (pre.lower(), lab[4:])
                    else:
                        p2["label"] = "%s %s" % (pre, lab)
                out["places"].append(p2)
            for p in m["people"]:
                if bare and not first:
                    break
                p2 = json.loads(json.dumps(p))
                p2["id"] = rid(p["id"])
                p2["pos"] = tile(p["pos"], cx, cy)
                if p.get("bed") is not None:
                    p2["bed"] = tile(p["bed"], cx, cy)
                out["people"].append(p2)
            for b in m["bonds"]:
                if bare and not first:
                    break
                if not first and "pc" in (b["a"], b["b"]):
                    continue
                b2 = dict(b)
                b2["a"], b2["b"] = rid(b["a"]), rid(b["b"])
                out["bonds"].append(b2)
            for o in m["opinions"]:
                if bare and not first:
                    break
                if not first and "pc" in (o["from"], o["to"]):
                    continue
                o2 = dict(o)
                o2["from"], o2["to"] = rid(o["from"]), rid(o["to"])
                out["opinions"].append(o2)
            for s in m["stores"]:
                if bare and not first:
                    break
                s2 = json.loads(json.dumps(s))
                st = st_at[tuple(s["at"])]
                s2["at"] = rect(s["at"], fp[st["type"]], cx, cy)
                out["stores"].append(s2)
            for l in m["livestock"]:
                if bare and not first:
                    break
                l2 = dict(l)
                l2["place"] = rid(l["place"])
                out["livestock"].append(l2)
            n += 1
    # the gates stay on the map's edge (data checks it): the walkable edge tile nearest the old one
    walk = set()
    for path in sorted((ROOT / "game" / "data" / "terrain").glob("*.json")):
        for t in json.loads(path.read_text())["terrain"]:
            if t.get("walkable"):
                walk.add(t["char"])
    big_w, big_h = out["size"]
    gates = []
    for g in m.get("gates", []):
        x, y = g["pos"]
        if x == w - 1:
            cands = [(big_w - 1, yy) for yy in range(big_h)]
        else:
            cands = [(xx, big_h - 1) for xx in range(big_w)]
        cands = [c for c in cands if out_rows[c[1]][c[0]] in walk]
        best = min(cands, key=lambda c: abs(c[0] - x) + abs(c[1] - y))
        gates.append({"id": g["id"], "pos": list(best)})
    out["gates"] = gates
    out["notes"] = "make_big_map.py %dx%d of the slice map (measurement only)" % (kx, ky)
    meta["map"] = out
    d = out_dir / "slice_region"
    d.mkdir(parents=True, exist_ok=True)
    (d / "terrain.txt").write_text("\n".join(out_rows) + "\n")
    (d / "map.json").write_text(json.dumps(meta, indent=1))
    print("%dx%d: %d x %d tiles (%d), %d places, %d people, %d structures" % (
        kx, ky, out["size"][0], out["size"][1], out["size"][0] * out["size"][1],
        len(out["places"]), len(out["people"]), len(out["structures"])))


if __name__ == "__main__":
    main()
