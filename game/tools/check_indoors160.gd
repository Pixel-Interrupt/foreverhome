extends SceneTree
## 1.6 (indoors_together; systems/indoors.gd): idle people in the same building talk, or the one who knows more teaches
## the other; not from different buildings, nor with somebody they can't stand; by the hour alike; the same after a
## save; and in a made world left alone, indoors is livelier than it was.
##   godot --headless --path game --script res://tools/check_indoors160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Indoors := preload("res://sim/systems/indoors.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")
const Maker := preload("res://tools/duel_lib.gd")

const UTC := "2026-12-31T00:00:00Z"
var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	defs.load_dir("res://data")
	var names := ["idle_under_one_roof_they_talk", "one_teaches_the_other", "not_from_another_house_nor_with_an_enemy", "by_the_hour_alike",
			"a_save_in_the_middle", "a_made_world_left_alone"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += int(msg != "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## Two people with nothing to teach each other, sitting idle in a hut by the player: [world, a, b, the hut].
func _two() -> Array:
	var w := World.new()
	w.found(defs, 7, UTC, true)
	w._defs = defs
	w.time = (w.time / Clock.DAY) * Clock.DAY + 13 * Clock.HOUR
	var hut = null
	for s in w.structures:
		if hut == null and Places.indoors_at(w, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) != null:
			hut = s
	var at := Vector2i(int(hut.pos[0]), int(hut.pos[1]))
	w.pc_entity().pos = Places.free_beside(w, Rect2i(at, Vector2i(2, 2)), at)
	var out := [w]
	for i in 2:
		var e = Maker.person(w, defs, ["Osric", "Hild"][i], at + Vector2i(i, 0), [], "aggressive", "melee", {})
		e.tier = 1
		e.action = null
		e.skills = {}
		e.ai["goal"] = "idle"
		e.combat = {}
		out.append(e)
	Social.shift(w, out[1].id, out[2].id, 20.0)   # (they think well enough of each other to teach)
	Social.shift(w, out[2].id, out[1].id, 20.0)
	for o in w.living_people():
		if o != out[1] and o != out[2] and o.id != w.pc and o.pos != null and Places.indoors_at(w, defs, o.pos) == hut:
			o.pos = at + Vector2i(0, 40)
	out.append(hut)
	return out


func _run(w, secs: int) -> void:
	for i in secs / Sim.TICK:
		w.time += Sim.TICK
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.kind == "person" and e.action != null and e.action.type == "chat":
				Sim._chat_tick(w, defs, e)


func idle_under_one_roof_they_talk() -> String:
	var g := _two()
	var w = g[0]
	var was: float = Social.talk_lately(w, g[1])
	if not Indoors.sit(w, defs, g[1]) or g[1].action == null or g[2].action == null:
		return "they sat in silence"
	if g[1].action.has("teach"):
		return "a lesson from someone who knows nothing: %s" % [g[1].action]
	_run(w, 40 * 60)
	if g[1].action != null or g[2].action != null or Social.talk_lately(w, g[1]) <= was:
		return "the chat counted for nothing"
	var n := 1
	while Indoors.sit(w, defs, g[1]) and n < 20:
		_run(w, 40 * 60)
		n += 1
	print("   they talk %d times, and that's enough for a day" % n)
	return "" if n < 6 else "they never tire of it"


func one_teaches_the_other() -> String:
	var g := _two()
	var w = g[0]
	g[2].skills["cooking"] = 8.0
	g[1].skills["cooking"] = 1.0
	if not Indoors.sit(w, defs, g[1]) or not g[1].action.has("teach"):
		return "no lesson: %s" % [g[1].action]
	if int(g[1].action.by) != g[2].id:
		return "the wrong one teaches"
	_run(w, 40 * 60)
	var taught: Array = w.events.filter(func(ev): return ev.kind == "taught" and ev.who == [g[2].id, g[1].id])
	print("   %s; cooking 1 to %.2f" % [taught.map(func(ev): return ev.data), g[1].skills.cooking])
	if taught.is_empty():
		return "nothing was taught"
	Indoors.sit(w, defs, g[1])
	return "" if g[1].action == null or not g[1].action.has("teach") else "a second lesson the same day"


func not_from_another_house_nor_with_an_enemy() -> String:
	var g := _two()
	var w = g[0]
	var at: Vector2i = g[2].pos
	g[2].pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE).grow(1), at)
	if Places.indoors_at(w, defs, g[2].pos) == null and Indoors.sit(w, defs, g[1]):
		return "talked through the wall"
	g[2].pos = at
	Social.shift(w, g[1].id, g[2].id, -60.0)
	if Indoors.sit(w, defs, g[1]):
		return "talked with somebody they can't stand"
	Social.shift(w, g[1].id, g[2].id, 60.0)
	g[2].ai["goal"] = "gather_food"
	if Indoors.sit(w, defs, g[1]):
		return "held up somebody with work to do"
	g[2].ai["goal"] = "warm"
	return "" if Indoors.sit(w, defs, g[1]) else "nobody talks by the fire"


func by_the_hour_alike() -> String:
	var g := _two()
	var w = g[0]
	g[2].skills["cooking"] = 8.0
	g[1].skills["cooking"] = 1.0
	for i in [1, 2]:
		g[i].tier = 2
		g[i].t2 = {"activity": "idle"}
	Indoors.hour(w, defs, g[1])
	if g[1].skills.cooking <= 1.0 and g[1].learning.is_empty() and g[1].ai.get("sat") == null:
		return "nothing taught by the hour"
	var n: int = Social.chats_between(w, g[1], g[2])
	Indoors.hour(w, defs, g[2])
	return "" if n == 1 and Social.chats_between(w, g[1], g[2]) == 1 else "%d chats in the hour" % n


func a_save_in_the_middle() -> String:
	var g := _two()
	var w = g[0]
	g[2].skills["cooking"] = 8.0
	g[1].skills["cooking"] = 1.0
	Indoors.sit(w, defs, g[1])
	var a: Dictionary = Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(a)), defs)
	if r.world == null:
		return "%s" % [r.error]
	var b: Dictionary = Codec.to_dict(r.world, defs, "t")
	b["saved_at_utc"] = a["saved_at_utc"]
	if Codec.to_json(a) != Codec.to_json(b):
		var x := Codec.to_json(a)
		var y := Codec.to_json(b)
		var i := 0
		while i < mini(x.length(), y.length()) and x[i] == y[i]:
			i += 1
		return "the save comes back different: %s | %s" % [x.substr(maxi(0, i - 80), 160), y.substr(maxi(0, i - 80), 160)]
	_run(r.world, 40 * 60)
	_run(w, 40 * 60)
	return "" if absf(float(r.world.entities[g[1].id].skills.cooking) - float(g[1].skills.cooking)) < 0.0001 else "the lesson is lost with the save"


## A winter's day about the player's village, near and far, nobody handed anything, with and without: of the looks at
## somebody idle or warming themselves with company in the same building, how many find them talking.
func a_made_world_left_alone() -> String:
	var got := []
	for before in [true, false]:
		Indoors.off = before
		var w := World.new()
		w.found(defs, 5, UTC, true, {"map": "made", "start_place": "elderbourne"})
		w._defs = defs
		w.time = 47 * Clock.DAY + 6 * Clock.HOUR   # (winter)
		var silent := 0
		var together := 0
		var n0: int = w.events.size()
		for i in 24:
			var until: int = w.time + Clock.HOUR
			while w.time < until:
				Sim.step(w, defs)
			var by := {}
			for e in w.living_people():
				if e.id != w.pc and e.tier <= 2 and e.pos != null and String(e.ai.get("goal", "")) in Indoors.SITTING and (e.action == null or e.action.type == "chat"):
					var r = Places.indoors_at(w, defs, e.pos)
					if r != null:
						by.get_or_add(r.id, []).append(e)
			for k in by:
				if by[k].size() < 2:
					continue
				for e in by[k]:
					if e.action != null or int(e.t2.get("chatted_at", -1)) > w.time - Clock.HOUR:
						together += 1
					else:
						silent += 1
		var lessons := 0
		for j in range(n0, w.events.size()):
			lessons += int(w.events[j].kind == "taught")
		got.append([silent, together, lessons])
	Indoors.off = false
	print("   a winter's day, idle indoors with company: before, %d silent, %d talking, %d lessons; now, %d silent, %d talking, %d lessons" % (got[0] + got[1]))
	return "" if got[1][1] > got[0][1] and got[1][0] < got[0][0] and got[1][2] > got[0][2] else "indoors is as quiet as ever"
