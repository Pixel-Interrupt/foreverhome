#!/usr/bin/env python3
"""What each feature costs on the phone, from a pulled log (0.79, costs079).

Reads the `PERF sec:` lines main._process prints once a second while time runs (the simulation's
parts, Sim.PROF, summed over the second) and the `PERF view:` lines after them (the profiler's
parts: the map's layers, the HUD, the effects' drawing, the think's scorers), assigns every label
to a player-facing feature by game/tools/feature_map079.json (the same rules as
tools/feature_costs079.gd), and prints the feature table in real phone milliseconds.

    scripts/perf_by_feature.py build/logs/phone/live-perf4/wait1.txt [--json OUT] [--subs]

Logs from before 0.79 list only the eight costliest parts a second and name who took a long turn
("think Brida 414"): the names are taken out, the think's part number read as its stage, and what
the second's sim total has beyond the listed parts is shown as "smaller parts, not listed".
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MAP = os.path.join(HERE, "..", "game", "tools", "feature_map079.json")
BUDGET_MS = 1000.0 / 60.0
THINK_STAGES = ["needs", "wants", "crafts", "tools", "care", "preserve", "put away", "farm", "animals",
                "build", "calls", "aim", "plantings ahead", "site ahead", "land", "plantings", "best"]
SEC_RE = re.compile(r"PERF sec: (\d+) frames \((\d+) ran time, (\d+) ticks\).*?mean ms sim ([\d.]+), map ([\d.]+), "
                    r"hud ([\d.]+), save ([\d.]+), rest ([\d.]+); sim parts: ?(.*)$")
VIEW_RE = re.compile(r"PERF view: (\d+) frames; parts: ?(.*)$")
PART_RE = re.compile(r"(.+?) (\d+\.\d+)(?:, |$)")
VIEW_PREFIXES = ("map ", "fx ", "hud ", "labels ", "main ", "draw ")


def parse_parts(text):
    """'name 1.2, other, with comma 3.4' -> [(name, ms)]: the values always carry a decimal point."""
    return [(m.group(1), float(m.group(2))) for m in PART_RE.finditer(text.strip())]


def stage(k):
    if 100 <= k < 400:
        return "household wants"
    if 400 <= k < 400 + len(THINK_STAGES):
        return THINK_STAGES[k - 400]
    return "part %d" % k


def normalise(label):
    """A pre-0.79 label with a name in it, as 0.79 would have written it."""
    bits = label.split(" ")
    if label.startswith("think ") and bits[-1].isdigit():
        return "think " + stage(int(bits[-1]))
    if label.startswith("tier2 part ") or label == "tier2 part":
        return "tier2 part"
    if label.startswith("tier3 part"):
        return "tier3 part"
    return label


class FeatureMap:
    def __init__(self, path=MAP):
        with open(path) as f:
            d = json.load(f)
        self.features = d["features"]
        self.by_id = {f["id"]: f for f in self.features}
        self.rules = d["rules"]

    def rule_for(self, label, src):
        best, best_len = None, -1
        for r in self.rules:
            rs = r.get("src", "sim")
            if not (rs == src or (src == "prof" and rs in ("deep", "view"))):
                continue
            if r.get("is") == label:
                return r
            st = r.get("starts")
            if st is not None and label.startswith(st) and len(st) > best_len:
                best, best_len = r, len(st)
        return best

    def attribute(self, sources):
        """sources: {src: {label: ms}} -> ({feature: {"total", "subs"}}, unknown labels)."""
        top, nested, unknown = {}, [], []
        for src, acc in sources.items():
            for label, ms in acc.items():
                if ms <= 0:
                    continue
                r = self.rule_for(label, src)
                if r is None:
                    if src == "prof" and not label.startswith(VIEW_PREFIXES):
                        continue   # a deep label inside a part already counted
                    unknown.append(label)
                    top[src + "|" + label] = ["unknown", label, ms]
                    continue
                if r.get("skip"):
                    continue
                if "in" in r:
                    nested.append((r, label, ms))
                    continue
                top[src + "|" + label] = [r["f"], r.get("sub", ""), ms]
        for _ in range(3):   # a parent nested itself goes first
            later = []
            for r, label, ms in nested:
                parents = [k for k in top if any(k.endswith("|" + p) for p in r["in"])]
                if not parents:
                    later.append((r, label, ms))
                    continue
                have = sum(top[k][2] for k in parents)
                take = min(ms, have)
                for k in parents:
                    top[k][2] -= take * top[k][2] / have if have > 0 else 0
                top["nested|" + label] = [r["f"], r.get("sub", ""), take]
            nested = later
        out = {}
        for f, sub, ms in top.values():
            e = out.setdefault(f, {"total": 0.0, "subs": {}})
            e["total"] += ms
            e["subs"][sub] = e["subs"].get(sub, 0.0) + ms
        return out, unknown

    def name(self, fid):
        return self.by_id.get(fid, {}).get("name", fid)


def read_log(path):
    secs = []
    with open(path, errors="replace") as f:
        lines = f.readlines()
    for i, line in enumerate(lines):
        m = SEC_RE.search(line)
        if not m:
            continue
        frames = int(m.group(1))
        sec = {"frames": frames, "ran": int(m.group(2)), "ticks": int(m.group(3)),
               "sim": float(m.group(4)) * frames, "map": float(m.group(5)) * frames, "hud": float(m.group(6)) * frames,
               "save": float(m.group(7)) * frames, "rest": float(m.group(8)) * frames, "parts": {}, "view": {}}
        for name, ms in parse_parts(m.group(9)):
            k = normalise(name)
            sec["parts"][k] = sec["parts"].get(k, 0.0) + ms
        for j in range(i + 1, min(i + 3, len(lines))):   # its view line, when the build prints one
            v = VIEW_RE.search(lines[j])
            if v:
                for name, ms in parse_parts(v.group(2)):
                    sec["view"][name] = sec["view"].get(name, 0.0) + ms
                break
            if SEC_RE.search(lines[j]):
                break
        secs.append(sec)
    return secs


def table(path, fm, show_subs, out_json):
    secs = read_log(path)
    if not secs:
        print("%s: no PERF sec lines" % path)
        return None
    n = len(secs)
    frames = sum(s["frames"] for s in secs)
    tot = {k: sum(s[k] for s in secs) / n for k in ("sim", "map", "hud", "save", "rest")}
    sim_acc, view_acc, presence, worst = {}, {}, {}, {}
    listed = 0.0
    for s in secs:
        seen = set()
        for k, ms in s["parts"].items():
            sim_acc[k] = sim_acc.get(k, 0.0) + ms
            listed += ms
            seen.add(("sim", k))
        for k, ms in s["view"].items():
            view_acc[k] = view_acc.get(k, 0.0) + ms
            seen.add(("prof", k))
        for src, k in seen:
            r = fm.rule_for(k, src)
            f = (r or {}).get("f", "unknown")
            presence.setdefault(f, set()).add(id(s))
        per_f = {}
        one, _ = fm.attribute({"sim": s["parts"], "prof": s["view"]})
        for f, e in one.items():
            worst[f] = max(worst.get(f, 0.0), e["total"])
    unlisted = max(0.0, sum(s["sim"] for s in secs) - listed)
    sources = {"sim": {k: v / n for k, v in sim_acc.items()}, "prof": {k: v / n for k, v in view_acc.items()}}
    att, unknown = fm.attribute(sources)
    has_view = bool(view_acc)
    if not has_view:   # the map and HUD as wholes, when the build has no view line
        att["map (whole: no PERF view line)"] = {"total": tot["map"], "subs": {}}
        att["hud"] = {"total": tot["hud"], "subs": {}}
    if unlisted > 0.05 * n:
        att["sim: smaller parts, not listed"] = {"total": unlisted / n, "subs": {}}
    fps = frames / n
    print("\n== %s: %d seconds of PERF lines, %.1f frames a second; mean ms a second: sim %.1f, map %.1f, hud %.1f, save %.1f, rest %.1f"
          % (os.path.basename(path), n, fps, tot["sim"], tot["map"], tot["hud"], tot["save"], tot["rest"]))
    print("   (ms/frame is a 60 fps frame's share: ms a second / 60; budget %.1f ms)" % BUDGET_MS)
    print("%-64s %8s %8s %7s  %-22s %s" % ("feature", "ms/s", "ms/frame", "budget", "seconds it showed in", "worst second (ms)"))
    rows = sorted(att.items(), key=lambda kv: -kv[1]["total"])
    out = []
    for f, e in rows:
        ms_s = e["total"]
        pres = len(presence.get(f, ())) if f in presence else n
        print("%-64s %8.1f %8.2f %6.1f%%  %-22s %.1f" % (fm.name(f)[:64], ms_s, ms_s / 60.0, ms_s / 60.0 / BUDGET_MS * 100.0,
                                                       "%d of %d" % (pres, n), worst.get(f, ms_s)))
        if show_subs:
            for sub, sms in sorted(e["subs"].items(), key=lambda kv: -kv[1]):
                if sub and sms >= 0.1:
                    print("    %-60s %8.1f %8.2f %6.1f%%" % (sub[:60], sms, sms / 60.0, sms / 60.0 / BUDGET_MS * 100.0))
        out.append({"feature": f, "name": fm.name(f), "ms_s": ms_s, "seconds": pres, "worst": worst.get(f, ms_s), "subs": e["subs"]})
    if unknown:
        print("  labels no rule knows: %s" % sorted(set(unknown)))
    return {"log": path, "seconds": n, "fps": fps, "totals": tot, "rows": out}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("logs", nargs="+")
    ap.add_argument("--json")
    ap.add_argument("--subs", action="store_true", help="the lines under each feature")
    ap.add_argument("--map", default=MAP)
    a = ap.parse_args(argv)
    fm = FeatureMap(a.map)
    res = [r for r in (table(p, fm, a.subs, a.json) for p in a.logs) if r]
    if a.json:
        with open(a.json, "w") as f:
            json.dump(res, f, indent=1)
    return 0 if res else 1


if __name__ == "__main__":
    sys.exit(main())
