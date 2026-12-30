extends "res://tools/check_char130.gd"
## 1.5 (old_save_checks; the designer, 2026-12-27: "put that stuff in 1.5"): a world saved by an older release
## opens in this one with nothing lost and nothing broken: read without a word of complaint, its goods still
## add up, lived for a while live and by the day step, written and read again as it stood.
##   godot --headless --path game --script res://tools/check_oldsaves150.gd -- --fixtures /abs/fixtures/saves/releases
##   ... -- --world /abs/world.json   any save: a phone's (the lead's look before a phone build)
## tests/test_oldsaves150.py runs the first.

const Step := preload("res://sim/sim.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const HOURS := 3   # lived live


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var files := []
	if args.has("world"):
		files = [String(args.world)]
	elif args.has("fixtures"):
		for n in DirAccess.get_files_at(String(args.fixtures)):
			if n.contains("_release_") and n.ends_with(".json"):
				files.append(String(args.fixtures).path_join(n))
	var failed := 0 if not files.is_empty() else 1
	if files.is_empty():
		print("FAIL no release saves given (--fixtures or --world)")
	for f in files:
		var msg = _one(String(f))
		msg = msg if msg is String else "stopped by an error"
		print(("PASS " if msg == "" else "FAIL ") + String(f).get_file() + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## What a world holds, to compare one reading with another: people by name, goods by item, buildings by kind.
func _holds(w: World) -> Dictionary:
	var out := {"people": 0, "animals": 0, "structures": w.structures.size(), "bonds": w.bonds.size(), "time": w.time, "events": w.events.size()}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person":
			out.people += 1
		elif e.kind == "animal":
			out.animals += 1
		for st in e.inventory:
			out["i:" + String(st.item)] = int(out.get("i:" + String(st.item), 0)) + int(st.qty)
	for s in w.structures:
		out["s:" + String(s.type)] = int(out.get("s:" + String(s.type), 0)) + 1
		for st in s.get("storage", []):
			out["i:" + String(st.item)] = int(out.get("i:" + String(st.item), 0)) + int(st.qty)
	return out


func _differs(a: Dictionary, b: Dictionary) -> String:
	for k in a:
		if not is_same(a[k], b.get(k)):
			return "%s: %s, then %s" % [k, a[k], b.get(k)]
	for k in b:
		if not a.has(k):
			return "%s: none, then %s" % [k, b[k]]
	return ""


## The file as it is written (before anything reads it into a world), counted the same.
func _raw(path: String) -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var n := 0
	for e in d.get("entities", []):
		if String(e.kind) == "person":
			n += 1
	return {"people": n, "structures": d.get("structures", []).size(), "version": String(d.get("game_version", d.get("version", "")))}


func _one(path: String) -> String:
	var raw := _raw(path)
	var r := Store.read_world_file(path, defs)
	if r.world == null:
		return "it won't open: %s" % r.error
	var w: World = r.world
	w._defs = defs
	w.checks = true
	if not r.get("problems", []).is_empty():
		return "read with complaints: %s" % [r.problems.slice(0, 3)]
	var h := _holds(w)
	if h.people != raw.people or h.structures < raw.structures:
		return "something was lost: %s, now %d people and %d buildings" % [raw, h.people, h.structures]
	var bad := _problems(w)
	if bad != "":
		return "as opened: " + bad
	print("   %s (%s): %d people, %d animals, %d buildings" % [path.get_file(), raw.version, h.people, h.animals, h.structures])
	var out := OS.get_user_data_dir().path_join("oldsave_check.json")
	bad = _again(w, out)
	if bad != "":
		return "written and read again: " + bad
	for m in HOURS * 60:
		Step.step(w, defs)
	bad = _problems(w)
	if bad != "":
		return "%d hours on: %s" % [HOURS, bad]
	bad = _again(w, out)
	if bad != "":
		return "%d hours on, written and read again: %s" % [HOURS, bad]
	Skip.begin(w, defs)
	Chronicle.day(w, defs)
	Skip.finish(w, defs, 0)
	bad = _problems(w)
	if bad != "":
		return "a day skipped: " + bad
	bad = _again(w, out)
	DirAccess.remove_absolute(out)
	return "" if bad == "" else "a day skipped, written and read again: " + bad


func _again(w: World, out: String) -> String:
	Store.write_text(out, Codec.to_json(Codec.to_dict(w, defs, "check")))
	var r := Store.read_world_file(out, defs)
	if r.world == null:
		return String(r.error)
	return _differs(_holds(w), _holds(r.world))
