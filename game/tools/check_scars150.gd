extends "res://tools/check_char130.gd"
## 1.5 (scarred_land_costs; the designer: "Scarring land by digging it up should cause magic and oaksinging to
## fail nearby, proportionally. There needs to be a downside to strip mining the map"): systems/spoil.gd
## `scarred`, Strain.on_cast, Oaksong.falters. tests/test_scars150.py runs it.
##   godot --headless --path game --script res://tools/check_scars150.gd [-- --only name]

const Spoil := preload("res://sim/systems/spoil.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Oak := preload("res://sim/systems/oaksong.gd")
const MINE := ["the_more_is_dug_and_the_nearer_the_worse", "spells_fail_in_proportion", "tending_the_land_never_fails", "songs_fail_in_proportion",
		"a_failed_song_takes_only_its_price", "unscarred_ground_is_as_it_was", "casters_hold_back_and_speak_against_digging"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in MINE:
		if only != "" and name != only:
			continue
		var msg = call(name)
		msg = msg if msg is String else "stopped by an error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## `n` tiles about `at` (beyond `from` tiles off) kept as dug out, as Work.work_out leaves them listed.
func _scar(w: World, at: Vector2i, n: int, from := 1) -> void:
	var list: Array = w.entities[w.homestead].ai.get(Spoil.KEY, []).duplicate()
	var r := from
	while n > 0:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and n > 0:
					list.append("%d,%d,%d" % [at.x + dx, at.y + dy, Clock.day(w.time)])
					n -= 1
		r += 1
	w.entities[w.homestead].ai[Spoil.KEY] = list


func the_more_is_dug_and_the_nearer_the_worse() -> String:
	var at := Vector2i(60, 60)
	var got := []
	for n in [0, 2, 8, 60]:
		var w := _world()
		_scar(w, at, n)
		got.append(Spoil.scarred(w, at))
	var far := _world()
	_scar(far, at, 8, 6)
	print("   scarred by 0, 2, 8, 60 tiles close by: %s; by 8 at six tiles: %.2f" % [got.map(func(x): return snappedf(x, 0.01)), Spoil.scarred(far, at)])
	if got[0] != 0.0 or got[1] <= 0.05 or got[1] > 0.25 or got[2] <= got[1] * 3.0 or got[3] != 1.0:
		return "none, a little, more, all: %s" % [got]
	if Spoil.scarred(far, at) >= got[2] * 0.6 or Spoil.scarred(far, at + Vector2i(30, 30)) != 0.0:
		return "less from further off, and nothing from far"
	return "" if Spoil.scar_words(far, at + Vector2i(30, 30)) == "" and Spoil.scar_words(far, at).contains("fails here") else "said so: %s" % Spoil.scar_words(far, at)


func _caster(w: World):
	var e = Places.members(w, "brackenford")[0]
	if e.pos == null:
		e.pos = Places.area(w, "brackenford").get_center()
	return e


func spells_fail_in_proportion() -> String:
	var got := []
	for n in [0, 6, 60]:
		var w := _world()
		var e = _caster(w)
		_scar(w, e.pos, n)
		var failed := 0
		for i in 600:
			for p in w.map.places:
				var pe = Strain._pe(w, String(p.id))
				if pe != null:
					pe.ai.erase("strain")
			var land: Dictionary = Strain.on_cast(w, defs, e, "glimmer")
			failed += 1 if bool(land.awry) and bool(land.scar) else 0
		got.append([failed / 600.0, Spoil.fails(w, e.pos)])
	print("   spells failed, and the chance: %s" % [got])
	for g in got:
		if absf(g[0] - g[1]) > 0.07:
			return "as often as the chance says: %s" % [got]
	return "" if got[2][1] == Spoil.SCAR_FAILS and got[1][1] > 0.05 and got[1][1] < 0.35 else "in proportion: %s" % [got]


func tending_the_land_never_fails() -> String:
	var w := _world()
	var e = _caster(w)
	_scar(w, e.pos, 60)
	for i in 200:
		if bool(Strain.on_cast(w, defs, e, Strain.TEND).awry):
			return "it failed"
	return ""


func songs_fail_in_proportion() -> String:
	var got := []
	var d: Dictionary = defs.get_def("processes", "sing_lantern_staff")
	for n in [0, 6, 60]:
		var w := _world()
		var e = _caster(w)
		_scar(w, e.pos, n)
		var failed := 0
		for i in 600:
			failed += 1 if Oak.falters(w, defs, e, d, "sing_lantern_staff") else 0
		got.append([failed / 600.0, Spoil.fails(w, e.pos)])
	print("   songs failed, and the chance: %s" % [got])
	return "" if got.all(func(g): return absf(g[0] - g[1]) <= 0.07) and got[0][0] == 0.0 else "%s" % [got]


func a_failed_song_takes_only_its_price() -> String:
	var w := _world()
	var e = _caster(w)
	_scar(w, e.pos, 60)
	e.skills["oaksinging"] = 10.0
	var n := 0
	for i in 40:
		e.needs["rest"] = 90.0
		var had := Inventory.count(e.inventory, "lantern_staff")
		var t := w.events.size()
		Work._complete(w, defs, e, "sing_lantern_staff", null)
		var said: bool = w.events.slice(t).any(func(ev): return ev.kind == "song_failed")
		var made := Inventory.count(e.inventory, "lantern_staff") > had
		if said == made:
			return "either it is made or it is told it failed"
		if float(e.needs.rest) >= 90.0:
			return "its price is paid either way"
		n += 1 if said else 0
	print("   of 40 songs in torn ground, %d failed" % n)
	return "" if n > 8 and n < 32 else "about half: %d" % n


func unscarred_ground_is_as_it_was() -> String:
	var w := _world()
	var e = _caster(w)
	var s: int = w.rng.state
	Oak.falters(w, defs, e, defs.get_def("processes", "sing_lantern_staff"), "sing_lantern_staff")
	Strain.on_cast(w, defs, e, "glimmer")
	return "" if w.rng.state == s else "no draw of chance where nothing is dug"


func casters_hold_back_and_speak_against_digging() -> String:
	var w := _world()
	var e = _caster(w)
	if Strain.holds_back(w, defs, e):
		return "setup: free to cast"
	var folk := Places.members(w, "brackenford")
	for o in folk:
		o.spells.clear()
		o.skills.erase("oaksinging")
	var plain := Spoil.chance(w, defs, "brackenford", folk)
	folk[0].spells.append("glimmer")
	var less := Spoil.chance(w, defs, "brackenford", folk)
	if plain <= 0.0 or less >= plain:
		return "a village with a caster digs less: %.3f, %.3f" % [plain, less]
	_scar(w, e.pos, 60)
	return "" if Strain.holds_back(w, defs, e) else "by torn ground, only for need"
