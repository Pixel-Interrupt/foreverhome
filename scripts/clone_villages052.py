#!/usr/bin/env python3
"""0.52 investigation (branch mapsize052): a grown-up world on a bigger map, for measuring.

Takes a world saved on a `make_big_map.py KX KY --bare` map (an existing world loaded there
gains the copies' places, empty: `tools/bench_map052.gd --resave`) and fills every copy with
the first copy's villages as they stand: every structure (mirrored as the map is, stock and
all), every living villager of a map place (new ids, home bond to their copy's place, their
partner, parent and friend bonds and opinions among themselves), the ledger kept whole.
The player, bands, the dead, the event log and anything an `ai` key would point at another
entity by (claims, news, gifts) stay with the first copy or are dropped. Measurement only.

    python3 scripts/clone_villages052.py KX KY IN_WORLD_JSON OUT_WORLD_JSON
"""
import copy
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
W0, H0 = 384, 320
KEEP_AI = ("traits", "aim", "body", "ate", "plans", "expect", "built_count", "achieved", "lore",
           "traits_from_map", "map_build", "look", "spells_from_map")


def footprints():
    out = {}
    for path in sorted((ROOT / "game" / "data" / "structures").glob("*.json")):
        for d in json.loads(path.read_text())["structures"]:
            out[d["id"]] = d["footprint"]
    return out


def main():
    kx, ky = int(sys.argv[1]), int(sys.argv[2])
    d = json.loads(Path(sys.argv[3]).read_text())
    fp = footprints()
    ents = d["entities"]
    by_id = {e["id"]: e for e in ents}
    pids = d["place_ids"]
    base_places = {pid: eid for pid, eid in pids.items() if "_" not in pid}
    place_of_ent = {eid: pid for pid, eid in base_places.items()}
    home = {}
    for b in d["bonds"]:
        if b["type"] == "home" and b["b"] in place_of_ent:
            home[b["a"]] = place_of_ent[b["b"]]
    villagers = [e for e in ents if e["kind"] == "person" and e["alive"] and e["id"] in home and e["id"] != d["pc"]]
    base_structs = [s for s in d["structures"] if s["pos"][0] < W0 and s["pos"][1] < H0]
    nid = d["next_id"]
    ledger = d["ledger"]

    def stock(stacks):
        for st in stacks or []:
            ledger[st["item"]] = int(ledger.get(st["item"], 0)) + int(st["qty"])

    added_people = 0
    for n in range(1, kx * ky):
        cx, cy = n % kx, n // kx

        def tile(p):
            x, y = p
            if cx % 2:
                x = W0 - 1 - x
            if cy % 2:
                y = H0 - 1 - y
            return [x + cx * W0, y + cy * H0]

        def rect(p, size):
            x, y = p
            if cx % 2:
                x = W0 - x - size[0]
            if cy % 2:
                y = H0 - y - size[1]
            return [x + cx * W0, y + cy * H0]

        for s in base_structs:
            s2 = copy.deepcopy(s)
            s2["id"] = nid
            nid += 1
            s2["pos"] = rect(s["pos"], fp[s["type"]])
            s2.pop("alms_at", None)
            stock(s2.get("storage"))
            d["structures"].append(s2)
        ids = {}
        for e in villagers:
            e2 = copy.deepcopy(e)
            e2["id"] = nid
            ids[e["id"]] = nid
            nid += 1
            e2["pos"] = tile(e["pos"])
            if e.get("bed") is not None:
                e2["bed"] = tile(e["bed"])
            e2["action"] = None
            e2["tier"] = 2
            e2["ai"] = {k: v for k, v in e["ai"].items() if k in KEEP_AI}
            t2 = e2.get("t2") or {}
            e2["t2"] = {k: v for k, v in t2.items() if k in ("fed", "hungry_days", "activity", "work")}
            stock(e2.get("inventory"))
            ents.append(e2)
            added_people += 1
            d["bonds"].append({"id": nid, "type": "home", "a": e2["id"],
                               "b": pids["%s_%d" % (home[e["id"]], n)], "since": 0, "state": {}})
            nid += 1
        for b in list(d["bonds"]):
            if b["type"] in ("partner", "parent", "friend") and b["a"] in ids and b["b"] in ids:
                b2 = copy.deepcopy(b)
                b2["id"] = nid
                nid += 1
                b2["a"], b2["b"] = ids[b["a"]], ids[b["b"]]
                d["bonds"].append(b2)
        for row in list(d["opinions"]):
            if row[0] in ids and row[1] in ids:
                d["opinions"].append([ids[row[0]], ids[row[1]], row[2]])
    d["next_id"] = nid
    Path(sys.argv[4]).parent.mkdir(parents=True, exist_ok=True)
    Path(sys.argv[4]).write_text(json.dumps(d))
    print("%d villagers x %d copies: +%d people, %d structures, %d bonds, %d opinions" % (
        len(villagers), kx * ky - 1, added_people, len(d["structures"]), len(d["bonds"]), len(d["opinions"])))


if __name__ == "__main__":
    main()
