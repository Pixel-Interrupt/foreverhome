extends RefCounted
## 0.79 (costs079): the profiler's labels as the player's features (tools/feature_map079.json; the
## same rules as scripts/perf_by_feature.py). `attribute` takes the label totals of each source
## ("sim": Sim.PROF, "prof": Prof.acc, "needs": Needs.PROF, "tool": the tool's own) and returns
## {feature id: {total, subs: {sub: usec}}} plus the labels no rule knew. A nested label (`in`)
## takes its time out of the labels it runs inside, so nothing is counted twice.

const PATH := "res://tools/feature_map079.json"

var features: Array = []      # [{id, name, gives, cheaper}] in the file's order
var by_id := {}
var rules: Array = []


func _init() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	features = d.features
	for f in features:
		by_id[String(f.id)] = f
	rules = d.rules


## The rule for `label` from `src` ("sim", "prof", "needs", "tool"): an exact match first, else
## the longest matching start; null when none.
func rule_for(label: String, src: String):
	var best = null
	var best_len := -1
	for r in rules:
		var rs := String(r.get("src", "sim"))
		var ok_src: bool = rs == src or (src == "prof" and (rs == "deep" or rs == "view"))
		if not ok_src:
			continue
		if r.has("is") and String(r["is"]) == label:
			return r
		if r.has("starts") and label.begins_with(String(r.starts)) and String(r.starts).length() > best_len:
			best = r
			best_len = String(r.starts).length()
	return best


## Prof's view labels are the screen's own parts (not inside the simulation's laps).
static func is_view_label(label: String) -> bool:
	for p in ["map ", "fx ", "hud ", "labels ", "main ", "draw "]:
		if label.begins_with(p):
			return true
	return false


## sources: {src: {label: usec}}. Returns {"f": {id: {"total": usec, "subs": {sub: usec}}}, "unknown": [label...], "unplaced": [...]}.
func attribute(sources: Dictionary) -> Dictionary:
	var top := {}        # label -> [feature, sub, usec] for labels that partition their part
	var nested := []     # [rule, label, usec]
	var unknown := []
	var unplaced := []
	for src in sources:
		var acc: Dictionary = sources[src]
		for label in acc:
			var us: float = float(acc[label])
			if us <= 0.0:
				continue
			var r = rule_for(String(label), String(src))
			if r == null:
				if src == "prof" and not is_view_label(String(label)):
					unplaced.append(label)   # a deep label inside something already counted
					continue
				unknown.append(label)
				top[src + "|" + String(label)] = ["unknown", String(label), us]
				continue
			if bool(r.get("skip", false)):
				continue
			if r.has("in"):
				nested.append([r, String(label), us])
				continue
			top[_parent_key(src, String(label))] = [String(r.f), String(r.get("sub", "")), us]
	var left := nested
	for _pass in 3:   # take each nested label's time out of its parents', in proportion (a parent nested itself goes first)
		var later := []
		for n in left:
			var r: Dictionary = n[0]
			var parents := []
			var have := 0.0
			for p in r["in"]:
				for key in top:
					if key.ends_with("|" + String(p)):
						parents.append(key)
						have += float(top[key][2])
			if parents.is_empty():
				later.append(n)
				continue
			var take: float = minf(float(n[2]), have)
			for key in parents:
				top[key][2] = float(top[key][2]) - (take * float(top[key][2]) / have if have > 0.0 else 0.0)
			top["nested|" + n[1]] = [String(r.f), String(r.get("sub", "")), take]
		left = later
	for n in left:
		unplaced.append(n[1])
	var out := {}
	for key in top:
		var v: Array = top[key]
		var f: Dictionary = out.get(v[0], {"total": 0.0, "subs": {}})
		f.total = float(f.total) + float(v[2])
		f.subs[v[1]] = float(f.subs.get(v[1], 0.0)) + float(v[2])
		out[v[0]] = f
	return {"f": out, "unknown": unknown, "unplaced": unplaced}


static func _parent_key(src: String, label: String) -> String:
	return src + "|" + label


func name_of(id: String) -> String:
	return String(by_id.get(id, {}).get("name", id))
