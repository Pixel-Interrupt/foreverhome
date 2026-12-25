#!/usr/bin/env python3
"""Reads the Arena's match log and prints the balance at a glance.

The phone writes one JSON line a match to files/arena/matches.jsonl (and the one before, past
5 MB, to matches.prev.jsonl). Pull them with

    adb exec-out run-as app.foreverhome.game cat files/arena/matches.jsonl > matches.jsonl
    adb exec-out run-as app.foreverhome.game cat files/arena/matches.prev.jsonl > matches.prev.jsonl

then

    python3 scripts/arena_report.py matches.prev.jsonl matches.jsonl [--json]

Prints, for each matchup (opponent kind and how many on your side): the matches, your side's
wins / draws / losses, the opponents fielded and how they were matched, the average match
length; then damage by weapon or spell and by method, hit rates, critical blows, nerve checks;
then who died and who ran, by name.
"""
import argparse
import json
import sys
from collections import Counter, defaultdict


def read(paths):
    out = []
    for p in paths:
        try:
            with open(p, encoding="utf-8") as f:
                for n, line in enumerate(f, 1):
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        out.append(json.loads(line))
                    except ValueError:
                        print(f"{p}:{n}: not a match line, skipped", file=sys.stderr)
        except OSError as e:
            print(f"{p}: {e}", file=sys.stderr)
    return out


def side_size(m):
    return sum(1 for f in m.get("fighters", []) if f.get("side") == "you")


def report(matches):
    """Everything the printout shows, as plain data."""
    ups = defaultdict(lambda: {"n": 0, "won": 0, "lost": 0, "draw": 0, "seconds": 0, "foes": 0, "ratio": 0.0,
                               "your_fell": 0, "their_fell": 0})
    weapons = defaultdict(lambda: {"blows": 0, "landed": 0, "damage": 0, "crits": 0})
    methods = defaultdict(lambda: {"blows": 0, "landed": 0, "damage": 0, "crits": 0})
    nerve = Counter()
    died = Counter()
    ran = Counter()
    for m in matches:
        key = (m.get("foe", "?"), side_size(m))
        u = ups[key]
        u["n"] += 1
        o = m.get("outcome", {})
        w = o.get("winner", "")
        u["won" if w == "you" else "lost" if w == "foe" else "draw"] += 1
        u["seconds"] += int(o.get("seconds", 0))
        u["foes"] += sum(1 for f in m.get("fighters", []) if f.get("side") == "foe")
        u["ratio"] += float(m.get("matching", {}).get("ratio", 0.0))
        kind_of = {f.get("name"): f.get("kind") for f in m.get("fighters", [])}
        for p in m.get("summary", []):
            if p.get("fell"):
                u["your_fell" if p.get("side") == "you" else "their_fell"] += 1
                died[(p.get("name"), p.get("side"))] += 1
            elif p.get("broke") or p.get("fled"):
                ran[(p.get("name"), p.get("side"))] += 1
        for ev in m.get("events", []):
            k = ev.get("kind")
            d = ev.get("data", {})
            if k == "attacked":
                if d.get("cleave"):
                    continue
                attacker = ev.get("who", ["?"])[0]
                kind = kind_of.get(attacker, "person")
                what = d.get("spell") or d.get("item") or (f"{kind} bite" if kind not in ("person", "risen") else "bare hands")
                for table, key2 in ((weapons, what), (methods, d.get("method", "?"))):
                    t = table[key2]
                    t["blows"] += 1
                    if not d.get("missed"):
                        t["landed"] += 1
                    t["damage"] += int(d.get("damage", 0))
                    if d.get("critical"):
                        t["crits"] += 1
            elif k == "morale_held":
                nerve["held"] += 1
            elif k == "morale_broke":
                nerve["broke"] += 1
    return {"matchups": ups, "weapons": weapons, "methods": methods, "nerve": nerve, "died": died, "ran": ran}


def pct(a, b):
    return f"{100.0 * a / b:.0f}%" if b else "-"


def show(r, out=sys.stdout):
    ups = r["matchups"]
    print(f"{'opponent':<10} {'side':>4} {'matches':>7} {'won':>5} {'draw':>5} {'lost':>5} {'foes':>5} {'ratio':>5} "
          f"{'length':>7} {'yours fell':>10} {'theirs fell':>11}", file=out)
    for (foe, n), u in sorted(ups.items()):
        k = u["n"]
        secs = u["seconds"] / k
        print(f"{foe:<10} {n:>4} {k:>7} {pct(u['won'], k):>5} {pct(u['draw'], k):>5} {pct(u['lost'], k):>5} "
              f"{u['foes'] / k:>5.1f} {u['ratio'] / k:>5.2f} {int(secs // 60):>4}:{int(secs % 60):02d} "
              f"{u['your_fell'] / k:>10.2f} {u['their_fell'] / k:>11.2f}", file=out)
    for title, table in (("weapon or spell", r["weapons"]), ("method", r["methods"])):
        print(f"\n{title:<16} {'blows':>6} {'hit':>5} {'damage':>7} {'a blow':>7} {'crits':>6}", file=out)
        for name, t in sorted(table.items(), key=lambda kv: -kv[1]["damage"]):
            print(f"{str(name):<16} {t['blows']:>6} {pct(t['landed'], t['blows']):>5} {t['damage']:>7} "
                  f"{t['damage'] / max(1, t['landed']):>7.1f} {t['crits']:>6}", file=out)
    nv = r["nerve"]
    print(f"\nnerve checks: {nv['held'] + nv['broke']}, broke {pct(nv['broke'], nv['held'] + nv['broke'])}", file=out)
    for title, c in (("died", r["died"]), ("ran", r["ran"])):
        if c:
            print(f"\n{title}:", file=out)
            for (name, side), k in c.most_common(20):
                print(f"  {name} ({'yours' if side == 'you' else 'theirs'}) x{k}", file=out)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("files", nargs="+", help="matches.jsonl (and matches.prev.jsonl), oldest first")
    ap.add_argument("--json", action="store_true", help="the figures as JSON")
    a = ap.parse_args(argv)
    matches = read(a.files)
    if not matches:
        print("no matches")
        return 1
    r = report(matches)
    if a.json:
        print(json.dumps({"matchups": {f"{k[0]}|{k[1]}": v for k, v in r["matchups"].items()},
                          "weapons": r["weapons"], "methods": r["methods"], "nerve": r["nerve"],
                          "died": {f"{k[0]}|{k[1]}": v for k, v in r["died"].items()},
                          "ran": {f"{k[0]}|{k[1]}": v for k, v in r["ran"].items()}}, indent=1))
    else:
        print(f"{len(matches)} matches\n")
        show(r)
    return 0


if __name__ == "__main__":
    sys.exit(main())
