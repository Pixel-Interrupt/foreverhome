extends "res://tools/check_char130.gd"
## 1.5 (village_lights; the designer: "is there a point at which villagers start putting up lanterns?" ... "yeah
## log it for 1.5"): systems/village_lights.gd. tests/test_lights150.py runs it.
##   godot --headless --path game --script res://tools/check_lights150.gd [-- --only name]

const Lights := preload("res://sim/systems/village_lights.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Oak := preload("res://sim/systems/oaksong.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const VILLAGE := "brackenford"
const MINE := ["comfortable_they_want_lights", "wanting_anything_else_they_dont", "lights_go_by_what_is_dark", "villagers_put_them_up_and_keep_them_lit",
		"away_too", "a_smith_makes_a_lantern", "a_caster_keeps_a_glow_lantern", "an_oaksinger_sings_one", "short_of_wood_they_go_dark",
		"the_day_step_leaves_nobody_out_beside_one"]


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


## A village with no lamps, and its want asked with nothing pressing.
func _dark_village() -> Dictionary:
	var w := _world()
	var home := Places.area(w, VILLAGE)
	w.structures = w.structures.filter(func(s): return not (home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and bool(defs.get_def("structures", s.type).get("lamp", false))))
	w.index_structures(defs)
	var folk := Places.members(w, VILLAGE)
	for e in folk:   # (what each kind asks for is given by the case)
		e.spells.erase("glimmer")
		e.spells.erase("hearthglow")
		e.skills.erase("oaksinging")
		e.skills["smithing"] = 0.0
	return {"w": w, "home": home, "folk": folk}


func _ask(v: Dictionary, out := {}) -> Dictionary:
	return Lights.want(v.w, defs, VILLAGE, v.home, v.folk, Places.stock(v.w, defs, v.home), out)


func _lamps(v: Dictionary) -> Array:
	return v.w.structures.filter(func(s): return v.home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and bool(defs.get_def("structures", s.type).get("lamp", false)))


## Everything they need, put by.
func _comfort(v: Dictionary) -> void:
	var st = Places.stores(v.w, defs, v.home)[0]
	for it in [["bread", 200], ["dried_meat", 100], ["water", 200], ["firewood", 400], ["poles", 40], ["thatch", 60]]:
		if defs.has("items", it[0]):
			_give(v.w, st.storage, String(it[0]), int(it[1]))


func comfortable_they_want_lights() -> String:
	var v := _dark_village()
	var want := _ask(v)
	if String(want.get("type", "")) != "standing_torch":
		return "a torch, for people who can make nothing better: %s" % want
	var n := Lights.wanted(defs, v.folk.size())
	return "" if n >= 3 and n <= Lights.MOST and Lights.wanted(defs, 40) == Lights.MOST and Lights.wanted(defs, 1) == 3 else "lights for %d: %d" % [v.folk.size(), n]


func wanting_anything_else_they_dont() -> String:
	var v := _dark_village()
	for k in Lights.PRESSING:
		if not _ask(v, {k: {"u": 0.1}}).is_empty():
			return "short of %s" % k
	return ""


func lights_go_by_what_is_dark() -> String:
	var v := _dark_village()
	var n0 := Lights.dark(v.w, defs, v.home).size()
	var counts := [n0]
	for i in 8:
		var want := _ask(v)
		if want.is_empty():
			break
		if Priorities.plan(v.w, defs, v.folk[0], String(want.type)) != "":
			return "no room for light %d" % (i + 1)
		var p: Dictionary = v.w.plans[-1]
		var at := Vector2i(int(p.pos[0]), int(p.pos[1]))
		if v.w.map.terrain_at(at) == "path":
			return "not on the path"
		w_done(v.w)
		counts.append(Lights.dark(v.w, defs, v.home).size())
		if counts[-1] >= counts[-2]:
			return "each light, less in the dark: %s" % [counts]
	print("   in the dark: %s" % [counts])
	return "" if counts.size() > 1 and counts[-1] < n0 / 2 else "most of it lit: %s" % [counts]


## The last plan stood up at once.
func w_done(w: World) -> void:
	var p: Dictionary = w.plans.pop_back()
	w.structures.append({"id": 900000 + w.structures.size(), "type": p.type, "pos": p.pos, "fuel": 0.0})
	w.index_structures(defs)


func villagers_put_them_up_and_keep_them_lit() -> String:
	return _lived(false)


func away_too() -> String:
	return _lived(true)


func _lived(away: bool) -> String:
	var v := _dark_village()
	var w: World = v.w
	var days := 8 if away else 3
	var lit := 0
	var most := 0
	if away:
		Skip.begin(w, defs)
	else:
		_near(v)
	for d in days:
		_comfort(v)
		if away:
			Chronicle.run_days(w, defs, 1)
		else:
			_live(w, 24.0)
	if not away:
		_live(w, fposmod(23.0 - float(w.time % Clock.DAY) / Clock.HOUR, 24.0))
	for s in _lamps(v):
		most += 1
		lit += 1 if float(s.get("fuel", 0.0)) > 0.0 else 0
	print("   after %d days: %d lights, %d lit" % [days, most, lit])
	if most < 3:
		return "at least three lights: %d, wants %s, plans %s" % [most, Priorities.of(w, defs, v.folk[0]).keys(), w.plans.map(func(p): return p.type)]
	return "" if lit >= most - 1 else "kept lit: %d of %d" % [lit, most]


func _live(w: World, hours: float) -> void:
	for i in int(hours * 60.0):
		Sim.run(w, defs, 60)
		for need in w.pc_entity().needs:
			w.pc_entity().needs[need] = 90.0


## The player stood in the village, so it is lived a minute at a time.
func _near(v: Dictionary) -> void:
	var w: World = v.w
	var pc = w.pc_entity()
	pc.pos = Places.free_beside(w, Rect2i(v.home.get_center(), Vector2i.ONE), v.home.get_center())
	for m in Places.members(w, VILLAGE):
		if m.tier == 3:
			Tier3.lift_one(w, defs, m)
	Tiers.update(w, defs)


func a_smith_makes_a_lantern() -> String:
	var v := _dark_village()
	var smith = v.folk[0]
	smith.skills["smithing"] = 15.0
	var known: Array = smith.ai.get("recipes", [])
	smith.ai["recipes"] = known + ["forge_lantern"]
	var home: Rect2i = v.home
	if Places.station_in(v.w, defs, home, "forge") == null:
		_build(v.w, home, "forge", 10.0)
	var st = Places.stores(v.w, defs, home)[0]
	_give(v.w, st.storage, "iron", 6)
	var none := _ask(v)
	_give(v.w, st.storage, "charcoal", 30)
	var want := _ask(v)
	if String(none.get("type", "")) != "standing_torch":
		return "no charcoal to spare, a torch: %s" % none
	if String(want.get("craft", {}).get("pid", "")) != "forge_lantern":
		return "charcoal put by, a lantern to forge: %s" % want
	_give(v.w, st.storage, "lantern", 1)
	want = _ask(v)
	return "" if String(want.get("type", "")) == "standing_lantern" else "forged, it is hung: %s" % want


func a_caster_keeps_a_glow_lantern() -> String:
	var v := _dark_village()
	var w: World = v.w
	var caster = v.folk[0]
	caster.spells.append("glimmer")
	var st = Places.stores(w, defs, v.home)[0]
	_give(w, st.storage, "staff", 1)
	if String(_ask(v).get("type", "")) != "glow_lantern":
		return "a staff and a caster: %s" % _ask(v)
	var s := _build(w, v.home, "glow_lantern", 0.0)
	w.time += int(fposmod(21.0 - float(w.time % Clock.DAY) / Clock.HOUR, 24.0) * Clock.HOUR)
	if Lights.to_charge(w, defs, caster, v.home) == null:
		return "dark at dusk: it's for the caster to see to"
	if v.folk.size() > 1 and Lights.to_charge(w, defs, v.folk[1], v.home) != null:
		return "nobody else can"
	Lights.wake_away(w, defs, caster, v.home)
	if float(s.get("fuel", 0.0)) <= 0.0:
		return "cast into, it glows"
	return "" if Lights.to_charge(w, defs, caster, v.home) == null else "and wants nothing more tonight"


func an_oaksinger_sings_one() -> String:
	var v := _dark_village()
	var w: World = v.w
	var singer = v.folk[0]
	singer.skills["oaksinging"] = 10.0
	var want := _ask(v)
	if Oak.tree_spot(w, defs, Oak.home_from(w, singer)).x < 0:
		return "a tree about home to sing beside"
	if String(want.get("craft", {}).get("pid", "")) != "sing_lantern_staff":
		return "a lantern-staff to sing: %s" % want
	var j := HomeCrafts.job(w, defs, singer, {"home_craft": want.craft})
	if String(j.get("pid", "")) != "sing_lantern_staff":
		return "a job for the singer: %s" % j
	for i in 12:
		if HomeCrafts.job(w, defs, singer, {"home_craft": want.craft}).is_empty():
			break
		HomeCrafts.act_away(w, defs, singer, j)
	want = _ask(v)
	return "" if String(want.get("type", "")) == "sung_lantern" else "sung, it is set in the ground: %s" % want


func short_of_wood_they_go_dark() -> String:
	var v := _dark_village()
	var w: World = v.w
	var t := _build(w, v.home, "standing_torch", 0.0)
	for s in Places.stores(w, defs, v.home):
		s.storage = s.storage.filter(func(st): return String(st.item) != "firewood")
	Priorities.forget(w)
	w.time += int(fposmod(21.0 - float(w.time % Clock.DAY) / Clock.HOUR, 24.0) * Clock.HOUR)
	if Places.lamp_to_keep(w, defs, v.home) == null:
		return "the torch wants its log"
	return "" if not Priorities.lamp_wood(w, defs, v.folk[0]) and float(t.get("fuel", 0.0)) == 0.0 else "no wood for it while the hearths want theirs"


## Found by the skipped-year census: whoever cast into a lantern was left beside it, and spent the night out there.
func the_day_step_leaves_nobody_out_beside_one() -> String:
	var v := _dark_village()
	var w: World = v.w
	var caster = v.folk[0]
	caster.spells.append("glimmer")
	var s := _build(w, v.home, "glow_lantern", 0.0)
	var bed := Vector2i(int(caster.bed.x), int(caster.bed.y)) if caster.bed != null else (v.home as Rect2i).get_center()
	caster.pos = bed
	Lights.wake_day(w, defs, caster, v.home)
	if float(s.get("fuel", 0.0)) <= 0.0:
		return "cast into, it glows"
	return "" if caster.pos == bed else "left at %s, not %s" % [caster.pos, bed]
