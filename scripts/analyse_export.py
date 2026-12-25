#!/usr/bin/env python3
"""Summarise a Foreverhome world export (or a save file): when the world is, who is in it,
how their needs stand, which bonds exist and what has happened.

    python3 scripts/analyse_export.py foreverhome-2026-11-09-day12.json
    python3 scripts/analyse_export.py world.json --json      # machine-readable
    python3 scripts/analyse_export.py world.json --csv days.csv   # also a per-day table

Standard library only. The format is documented in docs/SAVE_FORMAT.md. The slice's
balance analysis (M6): per person, hours in each need stage (rebuilt from the need_stage
and need_met events), mental breaks and the hours lost to them, word kept and broken,
what they made by process, what rotted on them; for the world, fires gone out and
everything that rotted. --csv writes one row a day: alive, deaths, stage entries, breaks,
items made.
"""
import argparse
import csv
import gzip
import json
import sys
from collections import Counter, defaultdict

DAY = 86400
HOUR = 3600
DEFAULT_CALENDAR = {"season_days": 15, "seasons": ["spring", "summer", "autumn", "winter"]}


def load(path):
    opener = gzip.open if path.endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8") as f:
        doc = json.load(f)
    if not isinstance(doc, dict) or doc.get("format") != "foreverhome-world":
        raise ValueError(f"{path} is not a Foreverhome world")
    return doc


def calendar(doc):
    return doc.get("definitions", {}).get("config", {}).get("calendar") or DEFAULT_CALENDAR


def describe(t, cal):
    cal = {"season_days": int(cal["season_days"]), "seasons": cal["seasons"]}
    day = t // DAY
    year_days = cal["season_days"] * len(cal["seasons"])
    season = cal["seasons"][(day // cal["season_days"]) % len(cal["seasons"])]
    return "Year %d, %s day %d, %02d:%02d" % (
        day // year_days + 1, season, day % cal["season_days"] + 1, (t % DAY) // HOUR, (t % HOUR) // 60)


def _who(ev, i=0):
    who = ev.get("who") or []
    return int(who[i]) if len(who) > i else None


def _hours(seconds):
    return round(seconds / HOUR, 2)


def person_stats(doc):
    """Per person id: what the event log says happened to them (see the module docstring).

    Stage hours: each person's need is in one stage at a time (or none). A need_stage
    event (worse or easing) moves it to that stage, need_met to none; the time spent in the
    stage being left is credited to it. Whatever is open at the end of the world (or at the
    person's death) is closed there. Breaks pair break_started with the next break_ended.
    """
    now = int(doc["clock"]["game_seconds"])
    died_at = {int(e["id"]): int(e.get("died") or 0) for e in doc["entities"] if e["kind"] == "person" and not e.get("alive", True)}
    stats = {int(e["id"]): {
        "stage_hours": {}, "breaks": 0, "break_hours": 0.0, "obligations_broken": 0, "kept_word": 0,
        "made": {}, "rotted": {},
    } for e in doc["entities"] if e["kind"] == "person"}
    stage_open = defaultdict(dict)   # person -> need -> (stage, since)
    break_open = {}                  # person -> since
    stage_hours = defaultdict(lambda: defaultdict(float))
    for ev in sorted(doc["events"], key=lambda ev: int(ev["t"])):
        t = int(ev["t"])
        kind = ev["kind"]
        p = _who(ev)
        if p not in stats:
            continue
        s = stats[p]
        data = ev.get("data") or {}
        if kind in ("need_stage", "need_met"):
            need = data.get("need", "")
            prev = stage_open[p].pop(need, None)
            if prev is not None:
                stage_hours[p][f"{need}:{prev[0]}"] += t - prev[1]
            if kind == "need_stage":
                stage_open[p][need] = (data.get("stage", ""), t)
        elif kind == "break_started":
            s["breaks"] += 1
            break_open[p] = t
        elif kind == "break_ended":
            since = break_open.pop(p, None)
            if since is not None:
                s["break_hours"] += (t - since) / HOUR
            elif "hours" in data:
                s["break_hours"] += float(data["hours"])
        elif kind == "obligation_broken":
            s["obligations_broken"] += 1
        elif kind == "kept_word":
            s["kept_word"] += 1
        elif kind == "made":
            by = s["made"].setdefault(data.get("process", "?"), {})
            for item, qty in (data.get("made") or {}).items():
                by[item] = by.get(item, 0) + int(qty)
        elif kind == "rotted":
            item = data.get("item", "?")
            s["rotted"][item] = s["rotted"].get(item, 0) + int(data.get("qty", 0))
    for p, s in stats.items():
        end = died_at.get(p) or now
        for need, (stage, since) in stage_open[p].items():
            stage_hours[p][f"{need}:{stage}"] += max(0, end - since)
        if p in break_open:
            s["break_hours"] += max(0, end - break_open[p]) / HOUR
        s["stage_hours"] = {k: _hours(v) for k, v in sorted(stage_hours[p].items())}
        s["break_hours"] = round(s["break_hours"], 2)
        s["made"] = {k: dict(sorted(v.items())) for k, v in sorted(s["made"].items())}
        s["rotted"] = dict(sorted(s["rotted"].items()))
    return stats


def per_day(doc):
    """One row a game day (day 1 = the first): people alive at its end, deaths, entries into
    a worse need stage, breaks begun, items made."""
    now = int(doc["clock"]["game_seconds"])
    people = [e for e in doc["entities"] if e["kind"] == "person"]
    deaths_on = Counter()
    stages_on = Counter()
    breaks_on = Counter()
    made_on = Counter()
    for ev in doc["events"]:
        d = int(ev["t"]) // DAY + 1
        kind = ev["kind"]
        data = ev.get("data") or {}
        if kind == "died":
            deaths_on[d] += 1
        elif kind == "need_stage" and data.get("worse", True):
            stages_on[d] += 1
        elif kind == "break_started":
            breaks_on[d] += 1
        elif kind == "made":
            made_on[d] += sum(int(q) for q in (data.get("made") or {}).values())
    rows = []
    for d in range(1, now // DAY + 2):
        end = d * DAY
        alive = sum(1 for e in people if e.get("alive", True) or int(e.get("died") or 0) >= end)
        rows.append({"day": d, "alive": alive, "deaths": deaths_on[d], "stage_entries": stages_on[d],
                     "breaks": breaks_on[d], "items_made": made_on[d]})
    return rows


def write_csv(rows, path):
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["day", "alive", "deaths", "stage_entries", "breaks", "items_made"])
        w.writeheader()
        w.writerows(rows)


def summarise(doc):
    cal = calendar(doc)
    t = int(doc["clock"]["game_seconds"])
    year_s = int(cal["season_days"]) * len(cal["seasons"]) * DAY
    names = {e["id"]: e["name"] for e in doc["entities"]}
    stats = person_stats(doc)
    people = []
    for e in doc["entities"]:
        if e["kind"] != "person":
            continue
        people.append({
            "id": e["id"],
            "alive": e.get("alive", True),
            "health": round(e.get("health", 100.0), 1),
            "pos": e.get("pos"),
            "walking": bool(e.get("action")),
            "name": e["name"],
            "age_years": (t - int(e["born"])) // year_s,
            "is_pc": e["id"] == doc["pc"],
            "needs": {k: round(v, 1) for k, v in sorted(e["needs"].items())},
            "carrying": {s["item"]: s["qty"] for s in e["inventory"]},
            **stats[int(e["id"])],
        })
    rotted = Counter()
    for ev in doc["events"]:
        if ev["kind"] == "rotted":
            rotted[ev["data"].get("item", "?")] += int(ev["data"].get("qty", 0))
    return {
        "format_version": doc["format_version"],
        "game_version": doc.get("game_version"),
        "save_seq": doc["save_seq"],
        "data_fingerprint": doc.get("data_fingerprint", "")[:12],
        "has_definitions": "definitions" in doc,
        "when": describe(t, cal),
        "game_days": round(t / DAY, 2),
        "homestead": names.get(doc["homestead"]),
        "map": doc.get("map", {}).get("id"),
        "structures": dict(Counter(s["type"] for s in doc.get("structures") or [])),
        "people": people,
        "places": [e["name"] for e in doc["entities"] if e["kind"] == "place"],
        "bonds": dict(Counter(b["type"] for b in doc["bonds"])),
        "opinions": len(doc["opinions"]),
        "events": dict(Counter(ev["kind"] for ev in doc["events"])),
        "deaths": [{"who": names.get(ev["who"][0]), "cause": ev["data"].get("cause"), "when": describe(int(ev["t"]), cal)}
                   for ev in doc["events"] if ev["kind"] == "died"],
        # Need pressure: how often each need reached each stage (getting worse only).
        "stages_reached": dict(Counter(f'{ev["data"]["need"]}:{ev["data"]["stage"]}' for ev in doc["events"]
                                       if ev["kind"] == "need_stage" and ev["data"].get("worse"))),
        "fires_out": sum(1 for ev in doc["events"] if ev["kind"] == "fire_out"),
        "rotted": dict(sorted(rotted.items())),
        "history_entries": len(doc["homestead_history"]),
        "obituaries": len(doc["obituaries"]),
        "days": per_day(doc),
    }


def _items(d):
    return ", ".join(f"{n} {k}" for k, n in d.items()) or "none"


def text(s):
    out = [
        f"{s['homestead']}: {s['when']} ({s['game_days']} game days)",
        f"world format {s['format_version']}, game {s['game_version']}, save #{s['save_seq']}, "
        f"data {s['data_fingerprint']}" + ("" if s["has_definitions"] else " (save file: no definitions)"),
        "",
        "People:",
    ]
    for p in s["people"]:
        needs = ", ".join(f"{k} {v:g}" for k, v in p["needs"].items())
        where = f" at {p['pos']}" + (" (walking)" if p["walking"] else "") if p["pos"] else ""
        state = "" if p["alive"] else " DEAD"
        hurt = f", health {p['health']:g}" if p["alive"] and p["health"] < 100 else ""
        out.append(f"  {p['name']}{' (PC)' if p['is_pc'] else ''}{state}, {p['age_years']}{where}: {needs}{hurt}")
        out.append("    stage hours: " + (", ".join(f"{k} {v:g}" for k, v in p["stage_hours"].items()) or "none"))
        out.append(f"    breaks: {p['breaks']} ({p['break_hours']:g} h); word kept {p['kept_word']}, broken {p['obligations_broken']}")
        made = "; ".join(f"{proc}: {_items(items)}" for proc, items in p["made"].items()) or "nothing"
        out.append(f"    made: {made}")
        if p["rotted"]:
            out.append(f"    rotted on them: {_items(p['rotted'])}")
    out.append(f"Map: {s['map']}; structures: " + (", ".join(f"{n} {k}" for k, n in sorted(s["structures"].items())) or "none"))
    out.append("Bonds: " + (", ".join(f"{n} {k}" for k, n in sorted(s["bonds"].items())) or "none"))
    out.append(f"Opinions held: {s['opinions']}")
    out.append("Events: " + ", ".join(f"{n} {k}" for k, n in sorted(s["events"].items())))
    out.append("Stages reached: " + (", ".join(f"{k} x{n}" for k, n in sorted(s["stages_reached"].items())) or "none"))
    out.append(f"Fires gone out: {s['fires_out']}; rotted: {_items(s['rotted'])}")
    for d in s["deaths"]:
        out.append(f"Died: {d['who']} of {d['cause']}, {d['when']}")
    out.append(f"Deaths: {len(s['deaths'])}, homestead history entries: {s['history_entries']}, obituaries: {s['obituaries']}")
    return "\n".join(out)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("file", help="an export or save file (.json or .json.gz)")
    ap.add_argument("--json", action="store_true", help="print the summary as JSON")
    ap.add_argument("--csv", metavar="PATH", help="also write a per-day table (day, alive, deaths, stage entries, breaks, items made)")
    args = ap.parse_args(argv)
    try:
        s = summarise(load(args.file))
        if args.csv:
            write_csv(s["days"], args.csv)
    except (OSError, ValueError, KeyError) as e:
        print(f"can't read {args.file}: {e}", file=sys.stderr)
        return 2
    print(json.dumps(s, indent=2) if args.json else text(s))
    return 0


if __name__ == "__main__":
    sys.exit(main())
