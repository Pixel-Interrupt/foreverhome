#!/usr/bin/env python3
"""The world report (ask world_report): holds the facts game/tools/world_report.gd gathered (a pulled
phone folder, a save, or a fresh simulated world) to the expectations in scripts/expectations.json,
and writes a short markdown report: one line per expectation, GREEN, AMBER, or RED with the numbers
behind it, then per-village trends when there are daily lines.

    python3 scripts/world_report.py report.json                 # markdown to stdout
    python3 scripts/world_report.py report.json --out report.md
    python3 scripts/world_report.py report.json --json          # the verdicts, for checks

A debugging tool for the lead, not a game feature. Standard library only.
"""
import argparse
import json
import statistics
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXPECT = ROOT / "scripts" / "expectations.json"
ORDER = ["subsist", "beyond", "trade", "markets", "raids", "teeth", "need", "reasons", "progress", "shared", "loops", "parity", "links", "seeking", "happens", "strain", "invariants"]


def _pct(x):
    return "%d%%" % round(100 * x)


class Facts:
    def __init__(self, doc):
        self.doc = doc
        self.villages = doc.get("villages", {})
        self.lines = [l for l in doc.get("lines", []) if l.get("p") in self.villages]
        self.bands = [l for l in doc.get("lines", []) if l.get("p") == "bands"]
        self.by_place = defaultdict(list)
        for l in self.lines:
            self.by_place[l["p"]].append(l)
        for p in self.by_place:
            self.by_place[p].sort(key=lambda l: (l["d"], l.get("src") == "now"))

    def label(self, p):
        return self.villages.get(p, {}).get("label", p)

    def snaps(self, p):
        """A village's lines that carry a snapshot (food days and the rest), lived in."""
        return [l for l in self.by_place.get(p, []) if "fd" in l]

    def days(self):
        ds = {l["d"] for l in self.lines if l.get("src") != "now"}
        return len(ds)


def subsist(f, e):
    floor = e["floor_fd"]
    worst = None
    n_days = 0
    for p in f.villages:
        s = [l for l in f.snaps(p) if l.get("n", 0) >= 1]
        if not s:
            continue
        n_days = max(n_days, len(s))
        share = sum(1 for l in s if l["fd"] >= floor) / len(s)
        lo = min(l["fd"] for l in s)
        if worst is None or (share, lo) < (worst[1], worst[3]):
            worst = (p, share, len(s), lo)
    deaths = beside = 0
    for l in f.lines:
        n = sum(v for k, v in l.get("di", {}).items() if k in e["hunger_causes"])
        deaths += n
        if n and l.get("fd", -1) >= e["beside_food_fd"]:
            beside += n
    if worst is None:
        return "AMBER", "no village with people to judge"
    p, share, n, lo = worst
    v = "GREEN" if share >= e["green_share"] else ("AMBER" if share >= e["amber_share"] else "RED")
    if beside:
        v = "RED"
    elif deaths and v == "GREEN":
        v = "AMBER"
    return v, "worst %s: %s of %d days at %g+ days of food a head (least %g); %d died of hunger, %d of them beside food" % (
        f.label(p), _pct(share), n, floor, lo, deaths, beside)


def beyond(f, e):
    grew = judged = 0
    crafts = 0
    built = 0
    span = f.days()
    for p in f.villages:
        ls = f.by_place.get(p, [])
        crafts += sum(l.get("cr", 0) for l in ls if l.get("src") != "now")
        b = sum(l.get("bu", 0) for l in ls if l.get("src") != "now")
        built += b
        s = [l for l in f.snaps(p) if l.get("n", 0) >= 1]
        if len(s) >= 2 and s[-1]["d"] - s[0]["d"] >= e["min_days"]:
            judged += 1
            a, z = s[0], s[-1]
            food_a, food_z = a["fd"] * a["n"], z["fd"] * z["n"]
            stores_a, stores_z = sum(a.get("st", {}).values()), sum(z.get("st", {}).values())
            if z.get("bl", 0) > a.get("bl", 0) or food_z > food_a * e["food_grows_by"] or stores_z > stores_a or b > 0:
                grew += 1
        elif b > 0 and span >= e["min_days"]:
            judged += 1
            grew += 1
    if judged == 0:
        return "AMBER", "too short to see growth (%d days); %d craft rounds, %d buildings finished" % (span, crafts, built)
    share = grew / judged
    per_day = crafts / max(1, span)
    ok_grow = share >= e["grow_share_green"]
    ok_craft = per_day >= e["crafts_a_day_green"]
    if ok_grow and ok_craft:
        v = "GREEN"
    elif share >= e["grow_share_amber"] or ok_craft:
        v = "AMBER"
    else:
        v = "RED"
    return v, "%d of %d villages grew (buildings, food, or stores) over %d days; %.1f craft rounds a day, %d buildings finished" % (
        grew, judged, span, per_day, built)


def trade(f, e):
    c = f.doc.get("chains", {})
    deals = c.get("deals", 0)
    if not deals:
        if f.days() < e["min_days"]:
            return "AMBER", "no deals between villages in %d days (too short to judge)" % f.days()
        return "RED", "no deals between villages at all in %d days" % f.days()
    passed, hops = c.get("passed", 0), c.get("max_hops", 0)
    v = "GREEN" if passed >= e["passed_green"] and hops >= e["hops_green"] else "AMBER"
    return v, "%d deals, %d goods moved; %d passed on through another village (at most %d hands); goods went %d tiles on average, %d at most; %d came from beyond the map" % (
        deals, c.get("units", 0), passed, hops, c.get("dist_mean", 0), c.get("dist_max", 0), c.get("far_in", 0))


def markets(f, e):
    """1.3.2: somebody from elsewhere comes on market days (who comes follows from their goods, so a poor map's are quiet)."""
    ms = f.doc.get("markets", {})
    if not ms:
        return "AMBER", "no village holds a market"
    days = sum(m["days"] for m in ms.values())
    met = sum(m["met"] for m in ms.values())
    each = ", ".join("%s %d of %d%s" % (f.label(p), m["met"], m["days"], "" if m["near"] else " (no village in reach)")
                     for p, m in sorted(ms.items(), key=lambda x: f.label(x[0])))
    if days < e["min_days"]:
        return "AMBER", "too few market days to judge; somebody came to: %s" % each
    share = met / days
    v = "GREEN" if share >= e["green_share"] else ("AMBER" if share >= e["amber_share"] else "RED")
    return v, "somebody came to %s of market days: %s" % (_pct(share), each)


def raids(f, e):
    hungry = judged = total = war = 0
    for p in f.villages:
        ls = f.by_place.get(p, [])
        fd_on = {l["d"]: l["fd"] for l in ls if "fd" in l}
        for l in ls:
            if l.get("src") == "now":
                continue
            war += l.get("rw", 0)
            n = l.get("ra", 0)
            if not n:
                continue
            total += n
            fd = fd_on.get(l["d"] - 1, fd_on.get(l["d"]))
            if fd is not None:
                judged += n
                if fd < e["hungry_fd"]:
                    hungry += n
    bands = sum(l.get("ra", 0) for l in f.bands if l.get("src") != "now")
    tail = "; %d by bands, %d war raids" % (bands, war)
    if total == 0:
        return "AMBER", "no village raided in %d days%s" % (f.days(), tail)
    if judged == 0:
        return "AMBER", "%d raids, no food days to judge them by%s" % (total, tail)
    share = hungry / judged
    v = "GREEN" if share >= e["green_share"] else ("AMBER" if share >= e["amber_share"] else "RED")
    return v, "%d village raids, %s of those judged set out from under %g days of food a head%s" % (total, _pct(share), e["hungry_fd"], tail)


def teeth(f, e):
    """Whether anybody takes by force at all, for hunger or for greed (war parties, bands after goods, robbers on the road)."""
    n = Counter()
    for l in f.lines:
        if l.get("src") != "now":
            n["hunger"] += l.get("ra", 0)
            n["war"] += l.get("rw", 0)
            n["grudge"] += l.get("rj", 0)
    # Before 1.7 the log counted bands' raids without what sent them. A phone's log may be both, one after the other:
    # there, those before the first line that says are of no known kind; a fresh world's log is all one or the other.
    says = [l["d"] for l in f.bands if l.get("src") != "now" and any(k in l for k in ("rg", "rj", "wl"))]
    since = float("inf") if not says else (min(says) if f.doc.get("source") == "pull" else float("-inf"))
    for l in f.bands:
        if l.get("src") != "now":
            if l["d"] < since:
                n["unsaid"] += l.get("ra", 0)
                continue
            n["hunger"] += l.get("ra", 0) - l.get("rg", 0) - l.get("rj", 0)
            n["band"] += l.get("rg", 0)
            n["grudge"] += l.get("rj", 0)
            n["road"] += l.get("wl", 0)
    greed = n["war"] + n["band"] + n["road"]
    days = f.days()
    msg = "in %d days: %d raids for hunger, %d for greed (%d war parties, %d by bands, %d robberies on the road), %d for a grudge" % (
        days, n["hunger"], greed, n["war"], n["band"], n["road"], n["grudge"])
    if n["unsaid"]:
        msg += ", %d by bands with no word of why" % n["unsaid"]
    if n["hunger"] and greed:
        return "GREEN", msg
    if days < e["min_days"]:
        return "AMBER", msg + "; too short to judge (%d days)" % e["min_days"]
    if n["unsaid"]:
        return "AMBER", msg
    if not n["hunger"] and not greed:
        return "RED", msg
    return "AMBER", msg + "; none for " + ("greed" if n["hunger"] else "hunger")


def need(f, e):
    per = defaultdict(lambda: [0, 0])
    for l in f.lines:
        for nd, goals in l.get("gn", {}).items():
            ok = set(e["answers"].get(nd, []))
            for g, n in goals.items():
                per[nd][1] += n
                if g.split(":", 1)[-1] in ok:
                    per[nd][0] += n
    yes = sum(a for a, _ in per.values())
    all_ = sum(b for _, b in per.values())
    parts = ", ".join("%s %s of %d" % (nd, _pct(a / b), b) for nd, (a, b) in sorted(per.items()) if b)
    if all_ < e["min_samples"]:
        return "AMBER", "too few samples of people in need to judge (%d)%s" % (all_, ": " + parts if parts else "")
    share = yes / all_
    v = "GREEN" if share >= e["green_share"] else ("AMBER" if share >= e["amber_share"] else "RED")
    return v, "%s of %d hourly samples, someone whose worst need sapped them was seeing to it (%s)" % (_pct(share), all_, parts)


def _sum(f, key):
    """{name: hours} summed over every village's lived lines (not the "now" look)."""
    out = defaultdict(float)
    for l in f.lines:
        if l.get("src") == "now":
            continue
        for k, v in l.get(key, {}).items():
            out[k] += v
    return out


def _named(d, most=4):
    ks = sorted(d, key=lambda k: (-d[k], k))[:most]
    return ", ".join("%s %d h" % (k, round(d[k])) for k in ks)


def _verdict(share, amber, red):
    return "GREEN" if share <= amber else ("AMBER" if share <= red else "RED")


def reasons(f, e):
    """report_reasons: hours on goals with no need, want, aim, call, or chore behind them, or whose
    need or want was already met."""
    rk = _sum(f, "rk")
    total = sum(rk.values())
    bad = rk.get("?", 0) + rk.get("met", 0)
    kinds = ", ".join("%s %s" % (e["kinds"].get(k, k), _pct(v / total)) for k, v in sorted(rk.items(), key=lambda kv: -kv[1])) if total else ""
    if total < e["min_hours"]:
        return "AMBER", "too few sampled hours of villagers' goals to judge (%d)%s" % (total, ": " + kinds if kinds else "")
    rm = _sum(f, "rm")
    share = bad / total
    v = _verdict(share, e["amber_share"], e["red_share"])
    named = _named(rm)
    return v, "%s of %d sampled hours on goals with no reason (%d h) or one already met (%d h)%s; by kind: %s" % (
        _pct(share), total, rk.get("?", 0), rk.get("met", 0), (": " + named) if named else "", kinds)


def progress(f, e):
    """report_reasons: a goal held for hours with nothing to show for it."""
    rk = _sum(f, "rk")
    total = sum(rk.values())
    gs = {k: v for k, v in _sum(f, "gs").items() if k not in e["allow"]}
    stuck = sum(gs.values())
    if total < e["min_hours"]:
        return "AMBER", "too few sampled hours to judge (%d); %d hours stuck" % (total, stuck)
    share = stuck / total
    v = _verdict(share, e["amber_share"], e["red_share"])
    if gs and v == "GREEN" and max(gs.values()) >= e["amber_goal_hours"]:
        v = "AMBER"
    named = _named(gs)
    return v, "%s of %d sampled hours on a goal held %d+ hours with nothing to show for it%s" % (
        _pct(share), total, e["after_hours"], (": " + named) if named else "")


def shared(f, e):
    """report_reasons: more than two of a household on one goal and one target."""
    wp = {k: v for k, v in _sum(f, "wp").items() if k not in e["allow"]}
    days = max(1, f.days())
    rk = _sum(f, "rk")
    if sum(rk.values()) < e["min_hours"]:
        return "AMBER", "too few sampled hours to judge; %d hours piled on" % sum(wp.values())
    per_day = sum(wp.values()) / days
    v = "GREEN" if per_day <= e["amber_per_day"] else ("AMBER" if per_day <= e["red_per_day"] else "RED")
    named = _named(wp)
    return v, "%.1f hours a day with three or more of a household on one chore and one target%s" % (per_day, (": " + named) if named else "")


def loops(f, e):
    """report_loops: someone doing and undoing the same thing, with nothing done with it in between."""
    if not any("rk" in l for l in f.lines):
        return "AMBER", "no lived days to judge: a save alone doesn't say what was taken up and put down again"
    lp = {k: v for k, v in _sum(f, "lp").items() if k.split(": ")[-1] not in e["allow"]}
    if not lp:
        return "GREEN", "nobody did and undid the same thing over and over"
    worst = max(lp.values())
    v = "RED" if worst >= e["red_times"] else "AMBER"
    labels = {}
    for l in f.lines:
        for k in l.get("lp", {}):
            labels[k] = f.label(l["p"])
    named = ", ".join("%s of %s, %d times" % (k.split(": ")[0], labels.get(k, "?") + " (" + k.split(": ")[-1].replace("_", " ") + ")", lp[k])
                      for k in sorted(lp, key=lambda k: (-lp[k], k))[:5])
    return v, "did and undid the same thing, nothing done with it between: %s" % named


def _parity_split(par, allow):
    """(never done [(cat, id)], never had the chance [(cat, id, why)], the spells' one line or None).
    Older reports without the split count every missing item as never done."""
    if "never" not in par:
        miss = [(c, i) for c, ids in par.get("missing", {}).items() for i in ids if i not in allow]
        return miss, [], None
    never = [(c, i) for c, ids in par["never"].items() for i in ids if i not in allow]
    lacked = [(c, i, why) for c, d in par.get("no_chance", {}).items() for i, why in d.items() if i not in allow]
    sp = par.get("spells", {})
    line = None
    if sp.get("never", 0) > 0 and "spells" not in allow:
        known = sp.get("known", [])
        line = {"never": sp["never"], "of": sp.get("of", 0), "known": known, "counts": bool(known)}
    return sorted(never), sorted(lacked), line


def _spell_words(line, labels=None):
    labels = labels or {}
    known = line["known"]
    words = "%d of %d spells never cast by a villager: the day step casts nothing" % (line["never"], line["of"])
    if known:
        words += " (villagers knew %s)" % ", ".join(labels.get(i, i) for i in known)
    else:
        words += " (and no villager knew any of them)"
    return words


def parity(f, e):
    """report_parity: what the player can do that a villager could have done and never did. What no
    villager had the chance at (inputs, skill, recipe, plan, station, season, ground, animal) is
    listed apart and doesn't count; the spells are one line."""
    par = f.doc.get("parity")
    if not par:
        return "AMBER", "no parity facts in this report"
    allow = e["allow"]
    never, lacked, sp = _parity_split(par, allow)
    n = len(never) + (1 if sp and sp["counts"] else 0)
    uni = sum(par.get("universe", {}).values())
    v = "GREEN" if n == 0 else ("AMBER" if n <= e["red_most"] else "RED")
    by = defaultdict(list)
    for c, i in never:
        by[c].append(i)
    parts = ["%s %d (%s%s)" % (c, len(ids), ", ".join(ids[:int(e["name_most"])]), ", ..." if len(ids) > int(e["name_most"]) else "")
             for c, ids in sorted(by.items())]
    if sp:
        parts.append(_spell_words(sp) + ("" if sp["counts"] else ", not counted"))
    pc_only = [i for i in par.get("pc_only", []) if i not in allow]
    tail = "; the player did %d of them" % len(pc_only) if pc_only else ""
    tail += "; %d more no villager had the chance at, not counted" % len(lacked) if lacked else ""
    n_allowed = sum(1 for ids in par.get("missing", {}).values() for i in ids if i in allow)
    return v, "%d of %d things the player can make, build, cast, sing, or do a villager could have done and never did (%d allowed as the player's own)%s%s" % (
        n, uni, n_allowed, (": " + "; ".join(parts)) if parts else "", tail)


def _links_split(doc, e):
    """(unnamed, open): sources and goals in the data nobody has accounted for, and those marked
    partly or missing: [(key, entry, villagers without it or whose aim it is, or -1)]."""
    got = doc.get("links", {})
    tuning = set(e.get("tuning", []))
    unnamed, unsought = [], []
    for k, n in got.get("sources", {}).items():
        x = e["sources"].get(k)
        if x is None:
            if k.split(".", 1)[1] not in tuning:
                unnamed.append(k)
        elif x["how"] in ("partly", "missing"):
            unsought.append((k, x, n))
    for k, n in got.get("goals", {}).items():
        x = e["goals"].get(k)
        if x is None:
            unnamed.append("goal " + k)
        elif x["how"] in ("partly", "missing"):
            unsought.append(("goal " + k, x, n))
    unsought.sort(key=lambda t: (t[1]["how"] != "missing", -t[2], t[0]))
    return unnamed, unsought


def links(f, e):
    """report_links: what feeds a need, or is a life goal, that no villager goes after when short of it."""
    if not f.doc.get("links"):
        return "AMBER", "no links in this report"
    unnamed, unsought = _links_split(f.doc, e)
    if unnamed:
        return "RED", "nobody has said who seeks %s (scripts/expectations.json, links)" % ", ".join(sorted(unnamed))
    miss = [t for t in unsought if t[1]["how"] == "missing"]
    if len(unsought) <= e["amber_most"]:
        return "GREEN", "every source of every need has someone who seeks it"
    names = [k for k, _, _ in miss[:int(e["name_most"])]]
    return "AMBER", "%d sources of a need or life goals nobody seeks (%s%s), %d only partly" % (
        len(miss), ", ".join(names), ", ..." if len(miss) > len(names) else "", len(unsought) - len(miss))


def links_list(doc, expect):
    e = expect.get("links")
    if not e or not doc.get("links"):
        return []
    _, unsought = _links_split(doc, e)
    if not unsought:
        return []
    people = doc["links"].get("people", 0)
    out = ["", "### Needs nobody acts on", ""]
    for k, x, n in unsought:
        who = "" if n < 0 else (", the aim of %d of %d" % (n, people) if k.startswith("goal ") else ", %d of %d without" % (n, people))
        out.append("- **%s** (%s%s): %s%s" % (k, x["how"], who, x["by"], " [%s]" % x["ask"] if x.get("ask") else ""))
    return out


def seeking(f, e):
    """links_happen (1.6): each source marked as sought, whether those short of it really went after it."""
    sources = f.expect["links"]["sources"]
    doc = f.doc.get("seeking")
    if not doc:
        return "AMBER", "no days lived hour by hour in this report (--days, --then, or --live)"
    got = doc["by"]
    sought = [k for k, x in sources.items() if x["how"] == "sought" and k in e["acts"]]
    least = int(e["seen_least"])
    judged = [k for k in sought if got.get(k, {}).get("short", 0) >= least]
    never = [k for k in judged if got[k]["went"] == 0]
    if never:
        return "RED", "said to be sought, and nobody who went short ever went after it: %s" % ", ".join(never)
    if not judged:
        return "AMBER", "too few went short of anything in %d days to say" % doc["days"]
    low = min(judged, key=lambda k: got[k]["went"] / got[k]["short"])
    few = [k for k in sought if k not in judged]
    return "GREEN", "over %d days, those who went short went after each of the %d sources there was enough to judge (least: %s, %d%% of the days)%s" % (
        doc["days"], len(judged), low, 100 * got[low]["went"] // got[low]["short"], "; too few short of %s" % ", ".join(few) if few else "")


def seeking_list(doc):
    s = doc.get("seeking")
    if not s or not s.get("by"):
        return []
    out = ["", "### Going after what they lack", "", "Of %d person-days over %d days: short of it (and low on the need it feeds), went after it, and had it by the day's end (of those who went after it, and of those who didn't)." % (s.get("folk", 0), s["days"]),
           "", "| Source | Short | Went after it | Had it after | Had it anyway | By |", "|---|---|---|---|---|---|"]

    def share(a, b):
        return "%d%%" % round(100 * a / b) if b else "-"
    for k, r in sorted(s["by"].items(), key=lambda t: -t[1]["short"]):
        how = ", ".join("%s %d" % (a, n) for a, n in sorted(r["how"].items(), key=lambda t: -t[1])[:4])
        out.append("| %s | %d | %s | %s | %s | %s |" % (k, r["short"], share(r["went"], r["short"]), share(r["had"], r["went"]), share(r["had_idle"], r["short"] - r["went"]), how or "-"))
    return out


def seeks(doc):
    """links_happen: the day log's "seek" lines summed: ({need: [short, went, eased]}, {"need.source":
    people-days}, {"live": {need: short}, "skip": {need: short}})."""
    need, src, at = {}, defaultdict(int), {"live": defaultdict(int), "skip": defaultdict(int)}
    for l in doc.get("lines", []):
        if l.get("p") != "seek":
            continue
        for n, row in l.get("sk", {}).items():
            got = need.setdefault(n, [0, 0, 0])
            for i in range(3):
                got[i] += int(row[i])
            at["live" if l.get("live") else "skip"][n] += int(row[0])
        for k, v in l.get("sw", {}).items():
            src[k] += int(v)
    return need, dict(src), at


def happens(f, e):
    """links_happen: of the people short of a need, how many went after it; red when something said to
    be sought never was, though enough people were short of it where it could have been (`least`
    people-days; a source that is seldom what they lack has its own `least`, and its `note` says why)."""
    need, src, at = seeks(f.doc)
    if not need:
        return "AMBER", "no word of who went after what in this report"
    never, judged = [], 0
    for k, x in e["sources"].items():
        n = k.split(".", 1)[0]
        if sum(at[w][n] for w in x["in"]) < x.get("least", e["least"]):
            continue
        judged += 1
        if not src.get(k):
            never.append("%s (%s)" % (k, x["by"]))
    if never:
        return "RED", "people went short and nobody ever tried %s" % ", ".join(never[:int(e["name_most"])])
    if not judged:
        return "AMBER", "too few people went short of anything to judge"
    return "GREEN", "every one of %d ways to meet a need was used by somebody short of it" % judged


def happens_list(doc):
    need, src, _ = seeks(doc)
    if not need:
        return []
    out = ["", "### Who went after what they lacked (people, a day at a time)", "",
           "| Need | Short of it | Went after it | Better off for it | What they did |", "|---|---|---|---|---|"]
    for n, (short, went, eased) in sorted(need.items(), key=lambda t: -t[1][0]):
        ways = sorted(((v, k.split(".", 1)[1]) for k, v in src.items() if k.split(".", 1)[0] == n), key=lambda t: (-t[0], t[1]))
        out.append("| %s | %d | %d (%s) | %d (%s) | %s |" % (
            n, short, went, _pct(went / max(1, short)), eased, _pct(eased / max(1, went)), ", ".join("%s %d" % (k, v) for v, k in ways[:6]) or "nothing"))
    return out


def _settled(l, e):
    """Whether a village's strain that day is no more than its dug ground alone holds it at."""
    return "sp" in l and l.get("sk", 0) <= l["sp"] + e["over"]


def strain(f, e):
    """What dug ground alone holds the land at (`sp`) lasts as long as the pit does, and is judged by how high it is:
    a village should ease off before its land sours. Strain over that (magic's, or fresh digging settling) must heal."""
    yd = f.doc.get("year_days", 60)
    longest = (None, 0)
    told = []
    held = (None, 0)
    history = split = False
    for p in f.villages:
        s = f.snaps(p)
        if s and s[-1].get("sp", 0) > held[1]:
            held = (p, s[-1]["sp"])
        cur = [l for l in s if l.get("src") == "now"]
        if cur and cur[-1].get("sv", 0) > 0:
            told.append("%s %d%%%s" % (f.label(p), cur[-1]["sv"], ", all of it by dug ground" if _settled(cur[-1], e) else ""))
        s = [l for l in s if l.get("src") != "now"]
        history = history or len(s) >= 2
        split = split or any("sp" in l for l in s)
        run = 0
        last = None
        for l in s:
            if l.get("sv", 0) > 0 and not _settled(l, e):
                run = run + max(1, l.get("s", 1)) if last is None or l["d"] - last <= max(1, l.get("s", 1)) else 1
            else:
                run = 0
            last = l["d"]
            if run > longest[1]:
                longest = (p, run)
    p, run = longest
    msg = ("longest stretch strained past what dug ground holds %d days (%s)" % (run, f.label(p))) if p else "no stretch strained past what dug ground holds"
    msg += "; strained now: %s" % (", ".join(told) if told else "none")
    if held[0]:
        msg += "; dug ground alone holds %s at strain %d (the dead walk from %d)" % (f.label(held[0]), held[1], e["held_red"])
    if held[1] >= e["held_red"]:
        return "RED", msg
    if run >= e["red_years"] * yd:
        if not split:
            return "AMBER", msg + " (a log from before 1.7: it can't say how much is dug ground)"
        return "RED", msg
    if run >= e["amber_days"] or (told and not history):
        return "AMBER", msg + ("" if history else " (no history to say for how long)")
    return "GREEN", msg


def invariants(f, e):
    inv = f.doc.get("invariants", {})
    n = inv.get("count", 0)
    first = inv.get("first", [])
    v = "GREEN" if n == 0 else ("AMBER" if n <= e["amber_most"] else "RED")
    return v, "%d problems%s" % (n, (": " + "; ".join(first[:3])) if first else "")


CHECKS = {"subsist": subsist, "beyond": beyond, "trade": trade, "markets": markets, "raids": raids, "teeth": teeth, "need": need, "reasons": reasons,
          "progress": progress, "shared": shared, "loops": loops, "parity": parity, "links": links, "seeking": seeking, "happens": happens, "strain": strain, "invariants": invariants}


def verdicts(doc, expect):
    f = Facts(doc)
    f.expect = expect
    out = {}
    for k in ORDER:
        if k not in expect:
            continue
        v, why = CHECKS[k](f, expect[k])
        out[k] = {"title": expect[k].get("title", k), "verdict": v, "why": why}
    return f, out


def trends(f):
    rows = []
    for p in sorted(f.villages, key=f.label):
        s = [l for l in f.snaps(p) if l.get("src") != "now"]
        ls = [l for l in f.by_place.get(p, []) if l.get("src") != "now"]
        if len(s) < 2:
            continue
        fds = [l["fd"] for l in s if l.get("n", 0) >= 1] or [0]
        nc_food = sum(l.get("nc", {}).get("food", 0) for l in ls)
        deaths = sum(sum(l.get("di", {}).values()) for l in ls)
        rows.append("| %s | %d→%d | %g / %g / %g | %s | %d→%d | %.1f | %d / %d | %d | %d | %d |" % (
            f.label(p), s[0].get("n", 0), s[-1].get("n", 0), min(fds), statistics.median(fds), s[-1]["fd"], s[-1].get("fu", "-"),
            s[0].get("bl", 0), s[-1].get("bl", 0), sum(l.get("cr", 0) for l in ls) / max(1, len(ls)),
            sum(l.get("ra", 0) for l in ls), sum(l.get("rv", 0) for l in ls), sum(l.get("bo", 0) for l in ls), deaths, nc_food))
    if not rows:
        return []
    return ["", "### Villages, over the daily lines", "",
            "| Village | People | Food days a head (least / median / last) | Fuel days | Buildings | Crafts a day | Raids made / suffered | Born | Died | Hungry hours (sapped) |",
            "|---|---|---|---|---|---|---|---|---|---|"] + rows


def far_days(f):
    """report_reasons: a far (tier 3, or skipped) village's days, by the want each piece of work served."""
    rows = []
    for p in sorted(f.villages, key=f.label):
        ls = [l for l in f.by_place.get(p, []) if l.get("src") != "now" and l.get("fw")]
        if not ls:
            continue
        tot = defaultdict(float)
        for l in ls:
            for k, v in l["fw"].items():
                tot[k] += v
        all_ = sum(tot.values())
        top = sorted(tot, key=lambda k: -tot[k])[:8]
        rows.append("| %s | %d | %.1f | %s |" % (f.label(p), len(ls), all_ / len(ls), ", ".join("%s %s" % (k, _pct(tot[k] / all_)) for k in top)))
    if not rows:
        return []
    return ["", "### Far villages' days, by the want each piece of work served", "",
            "| Village | Days | Work hours a day (all members) | Share by want |", "|---|---|---|---|"] + rows


def parity_list(doc, expect):
    par = doc.get("parity")
    if not par:
        return []
    allow = expect.get("parity", {}).get("allow", {})
    labels = par.get("labels", {})
    pc_only = set(par.get("pc_only", []))
    never, lacked, sp = _parity_split(par, allow)
    uni = par.get("universe", {})
    out = ["", "### Never done by a villager, who could have (candidate asks)", ""]
    by = defaultdict(list)
    for c, i in never:
        by[c].append(i)
    for c, ids in sorted(by.items()):
        out.append("- **%s** (%d of %d): %s" % (c, len(ids), uni.get(c, 0),
                   ", ".join("%s%s" % (labels.get(i, i), " (the player did)" if i in pc_only else "") for i in ids)))
    if sp and sp["counts"]:
        out.append("- **cast**: " + _spell_words(sp, labels))
    if not by and not (sp and sp["counts"]):
        out.append("- nothing")
    if lacked or (sp and not sp["counts"]):
        out += ["", "### Never had the chance (no villager had what it takes in this run; not counted)", ""]
        byc = defaultdict(list)
        for c, i, why in lacked:
            byc[c].append((i, why))
        for c, items in sorted(byc.items()):
            out.append("- **%s** (%d): %s" % (c, len(items), "; ".join("%s%s: %s" % (labels.get(i, i), " (the player did)" if i in pc_only else "", why)
                                                                     for i, why in items)))
        if sp and not sp["counts"]:
            out.append("- **cast**: " + _spell_words(sp, labels))
    allowed = [i for ids in par.get("missing", {}).values() for i in ids if i in allow]
    if allowed:
        out.append("- allowed as the player's own: " + "; ".join("%s (%s)" % (i, allow[i]) for i in allowed))
    return out


def render(doc, out, f, expect=None):
    src = doc.get("source", "?")
    head = "## World report: %s" % src
    n_lines = len([l for l in doc.get("lines", []) if l.get("src") not in ("log", "now")])
    if src == "fresh":
        where = "%d daily lines simulated" % n_lines
    else:
        where = "%d daily lines from the phone, %d made from the event log" % (doc.get("phone_lines", n_lines), doc.get("log_lines", 0))
        if doc.get("lived_lines"):
            where += ", %d from days lived on it" % doc["lived_lines"]
    lines = [head, "",
             "%s; day %d (year %d), seed %s; %s; %d villages." % (
                 doc.get("path", ""), doc.get("day", 0), doc.get("day", 0) // max(1, doc.get("year_days", 60)) + 1, doc.get("seed", "?"),
                 where, len(doc.get("villages", {}))), ""]
    for k in ORDER:
        if k in out:
            o = out[k]
            lines.append("- **%s** %s: %s" % (o["verdict"], o["title"], o["why"]))
    lines += trends(f)
    lines += far_days(f)
    lines += parity_list(doc, expect or {})
    lines += links_list(doc, expect or {})
    lines += seeking_list(doc)
    lines += happens_list(doc)
    b = doc.get("bench")
    if b:
        lines += ["", "Day log cost on this world: a day's turn %.1f ms (most %.1f), an hour's sample %.1f ms, %d lines, %d bytes a day." % (
            b["turn_ms"].get("mean", 0), b["turn_ms"].get("most", 0), b["sample_ms"].get("mean", 0), b.get("lines", 0), b.get("bytes_a_day", 0))]
    dm = doc.get("day_ms")
    if dm:
        lines += ["", "Day log cost over the lived days: a day's turn %.1f ms (most %.1f, %d days); the run took %d s." % (
            dm.get("mean", 0), dm.get("most", 0), dm.get("n", 0), doc.get("secs", 0))]
    return "\n".join(lines) + "\n"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("report", help="the JSON game/tools/world_report.gd wrote")
    ap.add_argument("--expectations", default=str(EXPECT))
    ap.add_argument("--json", action="store_true", help="print the verdicts as JSON")
    ap.add_argument("--out", help="write the markdown here")
    a = ap.parse_args(argv)
    doc = json.loads(Path(a.report).read_text())
    expect = json.loads(Path(a.expectations).read_text())
    f, out = verdicts(doc, expect)
    if a.json:
        print(json.dumps(out, indent=1))
        return 0
    text = render(doc, out, f, expect)
    if a.out:
        Path(a.out).write_text(text)
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
