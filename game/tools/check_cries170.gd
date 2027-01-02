extends "res://tools/check_waylay160.gd"
## 1.7 (battle_cries; view/battle_cries.gd): a few of those who run into a clash shout for their village, never everyone,
## and the world is the same for it. tests/test_cries170.py runs it.
##   godot --headless --path game --script res://tools/check_cries170.gd [-- --only name | --save file]

const Combat := preload("res://sim/systems/combat.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const CRIES := "res://view/battle_cries.gd"
const CASES := ["eight_against_four", "six_against_six", "a_brawl_of_two", "nobody_shouts_at_a_wolf", "the_world_is_the_same"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	if args.has("save"):   # (a world for ui_bands170_check: eight by the player, and four of another village coming)
		var t := _sides(8, 4, 5)
		var f := FileAccess.open(String(args.save), FileAccess.WRITE)
		f.store_string(Codec.to_json(Codec.to_dict(t.w, defs, UTC)))
		f.close()
		quit(0)
		return
	var only := String(args.get("only", ""))
	var failed := 0
	for name in CASES:
		if only != "" and name != only:
			continue
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## `a` of one village and `b` of another (not the player's), `gap` tiles apart in the open by the player.
func _sides(a: int, b: int, gap := 2) -> Dictionary:
	var w := World.new()
	w.found(defs, 5, UTC)
	w._defs = defs
	w.time += 9 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var villages := []
	for p in w.map.places:
		if String(p.id) != home and not Places.members(w, String(p.id)).is_empty():
			villages.append(String(p.id))
	var at := Duel.wild_tile(w, pc.pos)
	pc.pos = at + Vector2i(0, 4)
	var out := {"w": w, "a": [], "b": [], "villages": villages.slice(0, 2)}
	for k in a + b:
		var mine := k < a
		var v: String = villages[0 if mine else 1]
		var p = Duel.person(w, defs, "%s%d" % ["Ash" if mine else "Bram", k], Places.area(w, v).get_center(), ["club"], "aggressive", "melee", {"strength": 14})
		p.ai["traits"] = ["bold", "steady"]
		preload("res://sim/systems/social.gd").form(w, "home", p.id, w.place_ids[v], {}, true)
		w._home_cache.erase(p.id)
		var i := k if mine else k - a
		p.pos = at + Vector2i((-i / 4) if mine else gap + i / 4, i % 4 - 2)
		p.tier = 1
		out["a" if mine else "b"].append(p)
	Tiers.update(w, defs)
	return out


## The fight, and what was shouted: [[words, who]].
func _fight(t: Dictionary, minutes := 20) -> Array:
	var C = load(CRIES)
	if C == null:
		return [["no cries", -1]]
	var c = C.new()
	var w = t.w
	var seen: int = w.events.size()
	var now := 1000
	var out := []
	for k in maxi(t.a.size(), t.b.size()):
		if k < t.a.size():
			Combat.engage(w, defs, t.a[k], t.b[k % t.b.size()])
		if k < t.b.size():
			Combat.engage(w, defs, t.b[k], t.a[k])
	for i in minutes * 6:
		while seen < w.events.size():
			c.heard(w, w.events[seen], now)
			seen += 1
		for d in c.due(w, now):
			out.append([d[1], d[0], now])
		Sim.run(w, defs, 10)
		now += 500
	print("   ", out)
	if out.is_empty():
		print("   ", t.a.map(func(p): return [p.tier, p.alive, p.combat.size(), Places.home_id(w, p)]), Places.members(w, t.villages[0]).size())
	return out


func _shouted(t: Dictionary, least: int, most: int) -> String:
	var got := _fight(t)
	if got.size() < least or got.size() > most:
		return "%d shouted" % got.size()
	var last := -9999
	for g in got:
		var e = t.w.entities.get(g[1])
		if e == null or g[0] != "For %s!" % Places.mid(t.w, Places.home_id(t.w, e)):
			return "%s isn't for their own village" % [g]
		if g[2] - last < 2000:
			return "two at once"
		last = g[2]
	return ""


func eight_against_four() -> String:
	return _shouted(_sides(8, 4), 2, 3)


func six_against_six() -> String:
	return _shouted(_sides(6, 6), 2, 3)


func a_brawl_of_two() -> String:
	var got := _fight(_sides(2, 1))
	return "" if got.is_empty() else str(got)


func nobody_shouts_at_a_wolf() -> String:
	var t := _sides(6, 0)
	var wolf = load("res://sim/systems/animals.gd").spawn_at(t.w, defs, "wolf", t.a[0].pos + Vector2i(2, 0))
	t.b = [wolf]
	var got := _fight(t)
	return "" if got.is_empty() else str(got)


func the_world_is_the_same() -> String:
	var a := _sides(8, 4)
	var b := _sides(8, 4)
	if _fight(a).is_empty():
		return "nobody shouted"
	for k in 8:
		Combat.engage(b.w, defs, b.a[k], b.b[k % 4])
		if k < 4:
			Combat.engage(b.w, defs, b.b[k], b.a[k])
	for i in 120:
		Sim.run(b.w, defs, 10)
	return "" if Codec.to_json(Codec.to_dict(a.w, defs, UTC)) == Codec.to_json(Codec.to_dict(b.w, defs, UTC)) else "the same fight came out another way"
