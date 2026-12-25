extends SceneTree
## 0.67.1: the Arena playtest's fixes (sim/systems/arena.gd, sim/save/arena_log.gd), headless.
##  - every opponent kind is matched to the side brought: alone, three, the whole household; a
##    boar is a sounder of boars against a village, never one; the matching is on the record
##  - a match starts at once: both sides engaged, the player too, whatever the range (a boar's
##    sight is 6, the sides start 11 apart), and blows fall within minutes, on every ground
##  - the summary counts each person's blows, landings, kills, who they fought, spells, and the
##    healing and warding they gave
##  - a match's record is whole (everyone at the start and the end, the blow-by-blow, the outcome,
##    the card) and is one line of the log; the log rotates past its size; nothing else is written
##  - the boar takes several good blows
##   godot --headless --path game --script res://tools/check_arena0671.gd -- [--playtest /abs/world16.json] [--dir /abs/tmp] [--only name]
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Arena := preload("res://sim/systems/arena.gd")
const ArenaLog := preload("res://sim/save/arena_log.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-30T00:00:00Z"

var defs: Defs
var playtest := ""
var scratch := ""
var failed := 0


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	scratch = String(args.get("dir", OS.get_user_data_dir().path_join("check_arena0671")))
	var names := ["every_kind_is_matched", "a_match_starts_at_once", "the_summary_counts_what_each_did",
			"the_record_is_whole_and_one_line", "the_log_rotates", "the_boar_takes_several_blows", "on_the_playtest_world"]
	var only := String(args.get("only", ""))
	for n in names:
		if only != "" and n != only:
			continue
		var why = call(n)
		var ok: bool = why == ""
		print(("PASS " if ok else "FAIL ") + n + ("" if ok else ": " + String(why)))
		if not ok:
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A fresh world: the player (a spear, Aggressive) at the homestead with Hale and Tamsin.
func _real(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	var pc := w.pc_entity()
	if Inventory.count(pc.inventory, "spear") == 0:
		Inventory.add(pc.inventory, "spear", 1)
		w.ledger_change("spear", 1)
	pc.stance = {"intent": "aggressive", "method": "melee"}
	return w


func _playtest():
	if playtest == "" or not FileAccess.file_exists(playtest):
		return null
	var r := Store.read_world_file(playtest, defs)
	return r.world


func _run(a, minutes := 45) -> String:
	for i in minutes:
		Sim.run(a, defs, 60)
		var why := Arena.over(a, defs)
		if why != "":
			return why
	return Arena.over(a, defs)


## The sides to try on a world: alone, the best three, everyone.
func _sides(real) -> Array:
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	var out := [[real.pc]]
	if all.size() >= 3:
		out.append(all.slice(0, 3))
	if all.size() > 3:
		out.append(all)
	return out


func _matched(real, label: String) -> String:
	for side in _sides(real):
		for f in ["band", "caster", "wolves", "boar", "dead"]:
			var a := Arena.build(real, defs, {"ground": "field", "foe": f, "side": side, "bout": 1})
			var mt: Dictionary = a.arena.get("matching", {})
			var foes: Array = a.arena.sides.foe.map(func(id): return a.entities[id])
			var you: Array = a.arena.sides.you.map(func(id): return a.entities[id])
			for k in ["yours", "theirs", "even", "ratio", "count", "added"]:
				if not mt.has(k):
					return "%s %s: the matching has no %s" % [label, f, k]
			var at_most: bool = foes.size() >= Arena.FOES_MOST
			if float(mt.ratio) < float(mt.even) - 1e-6 and not at_most and int(mt.bigger) == 0:
				return "%s %s with %d: matched short (%s)" % [label, f, side.size(), mt]
			if absf(Arena.power(a, defs, foes, you) - float(mt.theirs)) > 0.01:
				return "%s %s: the matching's figure isn't the side's" % [label, f]
			print("  %s, %d on your side v %s: %d of them (gear %d, skill +%.0f, fierce %d, bigger %d), ratio %.2f (even %.2f)" % [label, side.size(), f,
					foes.size(), int(mt.gear), float(mt.skill), int(mt.fierce), int(mt.bigger), float(mt.ratio), float(mt.even)])
			if f == "boar" and side.size() >= 3 and foes.size() < 2:
				return "%s: a lone boar against %d" % [label, side.size()]
	# more of you, more (or stronger) of them
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	if all.size() >= 3:
		for f in ["band", "wolves", "boar", "dead"]:
			var one := Arena.build(real, defs, {"ground": "field", "foe": f, "side": [real.pc], "bout": 2})
			var many := Arena.build(real, defs, {"ground": "field", "foe": f, "side": all, "bout": 2})
			if float(many.arena.matching.theirs) <= float(one.arena.matching.theirs):
				return "%s %s: the whole household isn't met by more (%.2f against %.2f)" % [label, f, float(many.arena.matching.theirs), float(one.arena.matching.theirs)]
	return ""


func every_kind_is_matched() -> String:
	var real := _real()
	# a household of fighters to bring: the homestead's people, armed
	for e in Arena.fighters(real, defs):
		if Inventory.count(e.inventory, "spear") == 0:
			Inventory.add(e.inventory, "spear", 1)
			real.ledger_change("spear", 1)
	return _matched(real, "fresh")


func a_match_starts_at_once() -> String:
	var real := _real()
	for g in Arena.GROUNDS:
		for f in Arena.FOES:
			var a := Arena.build(real, defs, {"ground": g, "foe": f, "bout": 3})
			var pc = a.pc_entity()
			if pc.combat.is_empty() or not pc.combat.has("target"):
				return "%s on %s: the player isn't in the fight at the start (%s)" % [f, g, pc.combat]
			for id in a.arena.sides.you + a.arena.sides.foe:
				var e = a.entities[id]
				if e.combat.is_empty():
					return "%s on %s: %s out of it at the start" % [f, g, e.name]
			var struck := -1
			for i in 8 * 6:
				Sim.run(a, defs, 10)
				if a.events.any(func(ev): return String(ev.kind) == "attacked"):
					struck = (i + 1) * 10
					break
			if struck < 0:
				return "%s on %s: no blow in 8 minutes" % [f, g]
	return ""


func the_summary_counts_what_each_did() -> String:
	var real := _real()
	var a := Arena.build(real, defs, {"ground": "field", "foe": "band", "bout": 4})
	var why := _run(a)
	var s := Arena.summary(a, defs)
	var dealt := 0
	var taken := 0
	for p in s.people:
		for k in ["blows", "landed", "crits", "kills", "fought", "casts", "healed", "warded", "fled", "hp", "hp_max", "strength"]:
			if not p.has(k):
				return "no %s for %s" % [k, p.name]
		if int(p.landed) > int(p.blows):
			return "%s landed more than struck" % p.name
		if int(p.dealt) > 0 and int(p.landed) == 0:
			return "%s dealt without landing" % p.name
		dealt += int(p.dealt)
		taken += int(p.taken)
	if dealt != taken or dealt <= 0:
		return "dealt %d, taken %d" % [dealt, taken]
	var kills: int = s.people.reduce(func(acc, p): return acc + int(p.kills), 0)
	var fell: int = s.people.filter(func(p): return p.fell).size()
	if kills > fell:
		return "%d kills, %d fell" % [kills, fell]
	if s.people.filter(func(p): return int(p.dealt) > 0 and p.fought.is_empty()).size() > 0:
		return "someone dealt damage and fought nobody"
	print("  a band (%s): %s" % [why, ", ".join(s.people.map(func(p): return "%s %d/%d %d" % [p.name, p.landed, p.blows, p.dealt]))])
	# healing and warding, given by hand in a match: Tamsin's copy mends Hale's, wards him, he is struck
	var b := Arena.build(real, defs, {"ground": "field", "foe": "band", "bout": 5})
	var you: Array = b.arena.sides.you.map(func(id): return b.entities[id])
	if you.size() < 2:
		return "no one to heal"
	var healer = you[0]
	var hurt = you[1]
	for sp in ["mend", "ward"]:
		if not healer.spells.has(sp):
			healer.spells.append(sp)
	healer.skills["magic"] = maxf(float(healer.skills.get("magic", 0.0)), 5.0)
	hurt.hp = 1
	var why2 := Magic.cast(b, defs, healer, "mend", hurt)
	if why2 != "":
		return "mend refused: " + why2
	var healed := int(hurt.hp) - 1
	Magic.cast(b, defs, healer, "ward", hurt)
	var foe = b.entities[int(b.arena.sides.foe[0])]
	var hp0 := int(hurt.hp)
	Combat._strike(b, defs, foe, hurt, 6, "melee", Combat.weapon_of(defs, foe, "melee"), false)
	var turned := mini(Magic.ward_armour(b, defs, hurt), maxi(0, 6 - int(Combat.armour_of(defs, hurt, b))))   # 0.68: what the ward stopped, past the armour
	var s2 := Arena.summary(b, defs)
	var ph: Dictionary = s2.people.filter(func(p): return int(p.id) == healer.id)[0]
	if int(ph.healed) != healed or healed <= 0:
		return "healed %d, counted %d" % [healed, int(ph.healed)]
	if int(ph.warded) != turned or turned <= 0:
		return "warded %d, counted %d (HP %d → %d)" % [turned, int(ph.warded), hp0, int(hurt.hp)]
	if int(ph.casts.get("mend", 0)) != 1 or int(ph.casts.get("ward", 0)) != 1:
		return "casts %s" % ph.casts
	print("  %s healed %d and warded %d" % [healer.name, int(ph.healed), int(ph.warded)])
	return ""


func the_record_is_whole_and_one_line() -> String:
	var real := _real()
	var dir := scratch.path_join("log_one")
	_clear(dir)
	var a := Arena.build(real, defs, {"ground": "palisade", "foe": "caster", "bout": 6})
	var why := _run(a)
	var rec := Arena.record(a, defs, {"utc": UTC, "version": "check", "real_day": 1})
	for k in ["match", "ground", "foe", "tuning", "matching", "fighters", "events", "outcome", "summary", "utc", "version", "real_day"]:
		if not rec.has(k):
			return "the record has no %s" % k
	var sides := {}
	for f in rec.fighters:
		sides[String(f.side)] = true
		for k in ["id", "name", "side", "kind", "age", "attributes", "hp", "hp_max", "strength", "armour", "end"]:
			if not f.has(k):
				return "%s has no %s" % [f.get("name", "?"), k]
		if String(f.kind) in ["person"] and not (f.has("skills") and f.has("stance") and f.has("weapon") and f.has("formation") and f.has("role") and f.has("spells")):
			return "%s: a person's fighting in full" % f.name
	if not (sides.has("you") and sides.has("foe")):
		return "a side missing from the record"
	var attacks: Array = rec.events.filter(func(ev): return String(ev.kind) == "attacked")
	if attacks.is_empty() or not attacks.all(func(ev): return ev.data.has("damage") and ev.data.has("method") and ev.has("t") and ev.who.size() == 2):
		return "the blow-by-blow is thin"
	if not attacks.any(func(ev): return ev.data.has("rolled") and ev.data.has("armour")):
		return "no roll or armour on the blows"
	if not rec.events.any(func(ev): return String(ev.kind) in ["morale_held", "morale_broke"]):
		print("  (no nerve check in this match)")
	if String(rec.outcome.why) != why:
		return "the outcome %s, the match %s" % [rec.outcome.why, why]
	var path := ArenaLog.append(rec, dir)
	if path == "":
		return "not written"
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	if lines.size() != 1:
		return "%d lines for one match" % lines.size()
	var back = JSON.parse_string(lines[0])
	if not back is Dictionary or int(back.match) != 6 or back.events.size() != rec.events.size():
		return "the line doesn't read back"
	var files := DirAccess.get_files_at(dir)
	if files.size() != 1:
		return "the folder holds %s" % [files]
	print("  one match: %d bytes, %d events, %d fighters" % [lines[0].length(), rec.events.size(), rec.fighters.size()])
	return ""


func the_log_rotates() -> String:
	var dir := scratch.path_join("log_rotate")
	_clear(dir)
	var rec := {"match": 0, "pad": "x".repeat(400)}
	for i in 5:
		rec.match = i
		ArenaLog.append(rec, dir, 1000)
	var main := dir.path_join(ArenaLog.FILE)
	var prev := dir.path_join(ArenaLog.PREV)
	if not FileAccess.file_exists(prev):
		return "no matches.prev.jsonl past the size"
	var now := ArenaLog.read(main)
	var was := ArenaLog.read(prev)
	if now.is_empty() or was.is_empty():
		return "a file empty after rotating"
	if int(now[-1].match) != 4:
		return "the newest isn't last in matches.jsonl"
	if now.size() + was.size() > 5 or int(was[-1].match) >= int(now[0].match):
		return "rotation lost or repeated matches (%d + %d)" % [now.size(), was.size()]
	if FileAccess.get_file_as_string(main).length() > 1000 + 500:
		return "matches.jsonl past its size"
	for i in range(5, 12):
		rec.match = i
		ArenaLog.append(rec, dir, 1000)
	if DirAccess.get_files_at(dir).size() != 2:
		return "more than two files: %s" % [DirAccess.get_files_at(dir)]
	return ""


## 0.67.1 (playtest: "I still one-shot boars"): the boar's data. A seasoned spearman's average blow
## (2d6 and a skill of 20's +5) takes three or more to bring it down, and its first blow doesn't
## bring it to 0 HP (its nerve's check: one blow didn't send it running either).
func the_boar_takes_several_blows() -> String:
	var d: Dictionary = defs.get_def("animals", "boar")
	var arm := int(d.armour)
	var whole := int(d.hp) + int(d.strength)
	var blow := Arena._expect("2d6", 5, arm)
	if whole / blow < 2.5:
		return "a 2d6+5 blow (%.1f through armour %d) against %d: %.1f blows" % [blow, arm, whole, whole / blow]
	if 12 + 5 - arm >= int(d.hp):
		return "the best 2d6+5 blow takes it to 0 HP at once"
	print("  boar: HP %d, Strength %d, armour %d: %.1f blows of 2d6+5, %.1f of a novice's bow" % [int(d.hp), int(d.strength), arm, whole / blow, whole / maxf(0.01, Arena._expect("d6", 0, arm) * 0.6)])
	return ""


func on_the_playtest_world() -> String:
	var real = _playtest()
	if real == null:
		print("  (no world given: --playtest)")
		return ""
	var before := _form(real)
	var why := _matched(real, "playtest")
	if why != "":
		return why
	var a := Arena.build(real, defs, {"ground": "home", "foe": "boar", "side": Arena.fighters(real, defs).map(func(e): return e.id), "bout": 7})
	if a.arena.sides.foe.size() < 2:
		return "a lone boar against the whole village"
	var end := _run(a)
	print("  the whole village v %d boars at home: %s" % [a.arena.sides.foe.size(), end])
	if _form(real) != before:
		return "the playtest world changed"
	return ""


func _form(w) -> String:
	var d := Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")
	return JSON.stringify(d)


func _clear(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
