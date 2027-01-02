extends SceneTree
## 0.95 (the designer: "Agnes is doing a shit job at adhering to Isolation's covenant ... obvs we
## need firewood and poles but take it from outside our border, ideally outside our influence
## entirely"): a village whose covenant is against felling fetches its wood outside its bounds, in
## every tier; and (the designer: "fights are watched") the player takes their handcart and load back
## up after a fight. tests/test_cov095.py runs it. PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those; `--playtest <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Carts := preload("res://sim/systems/carts.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Culture := preload("res://sim/systems/culture.gd")
const AI := preload("res://sim/systems/ai.gd")
const Land := preload("res://sim/systems/land.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Duel := preload("res://tools/duel_lib.gd")

const P := "homestead"
const FELL := ["fell_timber", "chop_firewood", "cut_poles"]

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["firewood_and_poles_are_felling", "refused_only_within_the_bounds", "wood_from_outside_in_the_bubble",
			"the_hourly_tier_goes_outside", "the_day_step_works_outside", "a_reload_goes_on_the_same",
			"the_player_takes_the_cart_back", "away_from_the_pile_told_then_taken", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 8 * Clock.HOUR   # summer
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
	return w


func _pe(w: World, pid: String):
	return w.entities[int(w.place_ids[pid])]


func _keep_no_felling(w: World, pid: String) -> void:
	var head = Trouble.decider(w, defs, pid)
	if head != null:
		head.skills["medicine"] = 1.0   # (1.7, healers_open_doors: a head who heals would come round to a covenant of their own)
	_pe(w, pid).ai[Covenant.KEY] = {"id": "no_felling", "by": head.id if head != null else -1}


func _folk(w: World, pid: String) -> Array:
	return w.living_people().filter(func(o): return o.id != w.pc and o.kind == "person" and Places.home_id(w, o) == pid)


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _empty_firewood(w: World, pid: String) -> void:
	var area: Rect2i = Covenant.bounds_rect(w, pid)
	for s in w.structures:
		if s.has("storage") and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			var n := Inventory.count(s.storage, "firewood")
			if n > 0:
				Inventory.take(s.storage, "firewood", n)
				w.ledger_change("firewood", -n)


func _forest_inside(w: World, b: Rect2i) -> Vector2i:
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null:
				for off in Work.AROUND:
					if w.map.has_tag(p + off, "forest"):
						return p
	return Vector2i(-1, -1)


## Minute by minute, where each of `pid`'s villagers is while felling, cutting firewood or poles.
func _watch(w: World, pid: String, minutes: int) -> Dictionary:
	var b := Covenant.bounds_rect(w, pid)
	var inf := Culture.border(w, pid).grow(Covenant.BOUNDS)
	var r := {"rounds": 0, "inside": 0, "in_influence": 0}
	var seen := {}
	var t0: int = w.time
	# 0.96: a round already under way when the watch begins (the designer's 12-20 world was saved with
	# Mabel mid-chop inside Isolation's bounds; she leaves it at her next think and goes outside) is
	# not counted: the watch is of what they choose from here on
	for o in _folk(w, pid):
		if o.tier == 1 and o.action != null and o.action.type == "work" and String(o.action.get("process", "")) in FELL and o.pos != null:
			seen["%d|%d,%d" % [o.id, o.pos.x, o.pos.y]] = true
	for m in minutes:
		Sim.run(w, defs, 60)
		for o in _folk(w, pid):
			if o.tier == 1 and o.action != null and o.action.type == "work" and String(o.action.get("process", "")) in FELL and o.pos != null:
				var k := "%d|%d,%d" % [o.id, o.pos.x, o.pos.y]
				if not seen.has(k):
					seen[k] = true
					if b.has_point(o.pos):
						r.inside += 1
					elif inf.has_point(o.pos):
						r.in_influence += 1
	var folk_ids := _folk(w, pid).map(func(o): return o.id)
	var broke := 0
	for ev in w.events:
		if int(ev.t) < t0:
			continue
		if String(ev.kind) == "made" and String(ev.data.get("process", "")) in FELL and int(ev.who[0]) in folk_ids:
			r.rounds += 1
		if String(ev.kind) == "covenant_broken" and String(ev.data.get("cov", "")) == "no_felling" and int(ev.who[0]) in folk_ids:
			broke += 1
	r["broke"] = broke
	return r


# --- 1. the covenant ---------------------------------------------------------------------------

func firewood_and_poles_are_felling() -> String:
	for pid in FELL:
		if Covenant.act_of_process(defs, pid) != "fell":
			return "%s isn't felling to the covenant" % pid
	return ""


func refused_only_within_the_bounds() -> String:
	var w := _world()
	_keep_no_felling(w, P)
	var v = _folk(w, P)[0]
	var b := Covenant.bounds_rect(w, P)
	var inside := _forest_inside(w, b)
	if inside.x < 0:
		print("  (no woods inside the homestead's bounds: the refusal checked from its middle)")
		inside = b.get_center()
	v.pos = inside
	var why: String = Covenant.process_refusal(w, defs, v, "chop_firewood")
	var keeps: bool = Covenant.keeps(w, defs, v, "fell")
	print("  (inside: \"%s\"; keeps today: %s)" % [why, keeps])
	if why == "":
		return "inside the bounds, with wood outside, cutting firewood wasn't refused"
	var out: Vector2i = Covenant.outside_spot(w, defs, v, "chop_firewood", "forest", P)
	if out.x < 0 or b.has_point(out):
		return "no spot outside the bounds: %s" % [out]
	v.pos = out
	if Covenant.process_refusal(w, defs, v, "chop_firewood") != "":
		return "outside the bounds it was refused"
	if Work.check(w, defs, v, "chop_firewood").why != "":
		return "outside, Work.check refused: " + Work.check(w, defs, v, "chop_firewood").why
	# the player is never stopped
	var pc = w.pc_entity()
	pc.pos = inside
	if Covenant.process_refusal(w, defs, pc, "chop_firewood") != "":
		return "the player was stopped"
	# the AI's search, from inside, gives the outside spot
	v.pos = inside
	var s: Vector2i = AI._nearest_tag_spot(w, defs, v.pos, "forest", "chop_firewood", v)
	if s.x < 0 or b.has_point(s):
		return "the AI's spot is inside the bounds: %s (bounds %s)" % [s, b]
	return ""


func wood_from_outside_in_the_bubble() -> String:
	var w := _world()
	_keep_no_felling(w, P)
	_empty_firewood(w, P)
	var r := _watch(w, P, 3 * 24 * 60)
	print("  (3 days: %d rounds of wood; seen at work inside the bounds %d, inside the influence %d; covenant broken %d)" % [r.rounds, r.inside, r.in_influence, r.broke])
	if r.rounds < 1:
		return "nobody fetched any wood"
	if r.inside > 0:
		return "%d times at work felling inside the bounds" % r.inside
	if r.broke > 0:
		return "the covenant was broken %d times" % r.broke
	var p := _problems(w)
	return p


func the_hourly_tier_goes_outside() -> String:
	var w := _world()
	_keep_no_felling(w, P)
	var b := Covenant.bounds_rect(w, P)
	for o in _folk(w, P):
		o.pos = b.get_center()
		var s: Vector2i = AI._nearest_tag_spot(w, defs, o.pos, "forest", "chop_firewood", o)
		var t: Vector2i = AI._nearest_tag_spot(w, defs, o.pos, "forest", "cut_poles", o)
		if s.x < 0 or t.x < 0:
			return "%s found no wood outside" % o.name
		if b.has_point(s) or b.has_point(t):
			return "%s's spot is inside the bounds" % o.name
		var plain: Vector2i = AI._nearest_tag_spot(w, defs, o.pos, "forest", "chop_firewood")
		print("  (%s: outside spot %d tiles off, the plain nearest %d)" % [o.name, maxi(absi(s.x - o.pos.x), absi(s.y - o.pos.y)), maxi(absi(plain.x - o.pos.x), absi(plain.y - o.pos.y))])
	return ""


func the_day_step_works_outside() -> String:
	var w := _world()
	var place = null
	for pl in w.map.places:
		if String(pl.id) == P:
			place = pl
	var before: Array = Land._ground(w, defs, place, "chop_firewood", 40.0)
	_keep_no_felling(w, P)
	var after: Array = Land._ground(w, defs, place, "chop_firewood", 40.0)
	var b := Covenant.bounds_rect(w, P)
	var c := Land.cell_size(defs)
	var inside_before := 0
	for it in before:
		var cell: int = it[0]
		if b.has_point(Vector2i((cell % Land.STRIDE) * c + c / 2, (cell / Land.STRIDE) * c + c / 2)):
			inside_before += 1
	for it in after:
		var cell: int = it[0]
		if b.has_point(Vector2i((cell % Land.STRIDE) * c + c / 2, (cell / Land.STRIDE) * c + c / 2)):
			return "the day step works a square inside the bounds"
	print("  (squares worked: %d before, %d inside the bounds; %d after, none inside)" % [before.size(), inside_before, after.size()])
	if after.is_empty():
		return "no ground at all"
	return ""


func a_reload_goes_on_the_same() -> String:
	var w := _world()
	_keep_no_felling(w, P)
	_empty_firewood(w, P)
	Sim.run(w, defs, 6 * Clock.HOUR)
	var d := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	for k in 12:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
	var a := Codec.to_dict(w, defs, "t")
	var b2 := Codec.to_dict(w2, defs, "t")
	for key in ["saved_at_utc", "save_seq"]:
		a.erase(key)
		b2.erase(key)
	if JSON.stringify(a) != JSON.stringify(b2):
		return "the reloaded world went on otherwise"
	return ""


# --- 2. the player's cart -----------------------------------------------------------------------

func _fight_and_end(w: World, pc) -> bool:
	var at: Vector2i = pc.pos + Vector2i(2, 0)
	if not w.map.walkable(at):
		at = pc.pos + Vector2i(0, 2)
	var foe = Duel.person(w, defs, "Foe", at, ["club"], "aggressive", "melee")
	foe.hostile = true
	Combat.engage(w, defs, foe, pc)
	var dropped: bool = pc.ai.has(Carts.DROPPED)
	Combat.leave_combat(w, foe)
	Combat.leave_combat(w, pc)
	for st in foe.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
	foe.inventory.clear()
	w.entities.erase(foe.id)
	return dropped


func _last(w: World, kind: String):
	for j in range(w.events.size() - 1, maxi(-1, w.events.size() - 200), -1):
		if String(w.events[j].kind) == kind:
			return w.events[j]
	return null


func the_player_takes_the_cart_back() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "handcart", 1)
	_give(w, pc, "stone", 25)
	if not _fight_and_end(w, pc):
		return "the player didn't drop the cart for the fight"
	if Inventory.count(pc.inventory, "handcart") != 0:
		return "the cart wasn't dropped"
	# a save between the drop and the taking up keeps the memory
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	Sim.run(w, defs, 2 * 60)
	Sim.run(w2, defs, 2 * 60)
	for ww in [w, w2]:
		var p = ww.pc_entity()
		if Inventory.count(p.inventory, "handcart") != 1:
			return "the cart wasn't taken back up (%s)" % ("reloaded" if ww == w2 else "live")
		if Inventory.count(p.inventory, "stone") != 25:
			return "the load came back short: %d stone" % Inventory.count(p.inventory, "stone")
		if _last(ww, "took_back") == null:
			return "no took_back event"
	print("  (\"%s\")" % load("res://view/event_text.gd").sentence(_last(w, "took_back"), w, defs))
	return _problems(w)


func away_from_the_pile_told_then_taken() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "handcart", 1)
	var start: Vector2i = pc.pos
	if not _fight_and_end(w, pc):
		return "no drop"
	# walked away before it was over
	var far := start
	for dx in range(6, 14):
		var p := start + Vector2i(dx, 0)
		if w.map.walkable(p) and w.structure_at(p) == null:
			far = p
	if far == start:
		return "no tile to walk to"
	pc.pos = far
	Sim.run(w, defs, 3 * 60)
	if Inventory.count(pc.inventory, "handcart") != 0:
		return "taken back from afar"
	var told = _last(w, "dropped_where")
	if told == null:
		return "not told where it lies"
	print("  (\"%s\")" % load("res://view/event_text.gd").sentence(told, w, defs))
	Sim.run(w, defs, 3 * 60)
	var n := 0
	for ev in w.events:
		if String(ev.kind) == "dropped_where":
			n += 1
	if n != 1:
		return "told %d times" % n
	pc.pos = start + Vector2i(1, 0) if w.map.walkable(start + Vector2i(1, 0)) else start
	Sim.run(w, defs, 2 * 60)
	if Inventory.count(pc.inventory, "handcart") != 1:
		return "not taken back on stepping beside it"
	return _problems(w)


# --- the designer's world ------------------------------------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var before := Invariants.check(w, defs).size()
	var iso := ""
	for pid in w.place_ids:
		if String(_pe(w, pid).name) == "Isolation":
			iso = String(pid)
	if iso == "":
		print("  (no Isolation on this land: skipped)")
		return ""
	print("  (Isolation keeps: %s; its folk: %s)" % [Covenant.of(w, iso), ", ".join(_folk(w, iso).map(func(o): return "%s t%d" % [o.name, o.tier]))])
	if str(Covenant.of(w, iso)) != "no_felling":   # (the designer's later worlds: Isolation keeps another covenant now, so felling at home is no breach)
		print("  (Isolation's covenant isn't against felling now: nothing to hold it to)")
		return ""
	_empty_firewood(w, iso)
	var res := _watch(w, iso, 24 * 60)
	print("  (a day: %d rounds of wood; at work inside the bounds %d, inside the influence %d; broken %d)" % [res.rounds, res.inside, res.in_influence, res.broke])
	if res.inside > 0:
		return "%d times felling inside Isolation's bounds" % res.inside
	var after := Invariants.check(w, defs).size()
	if after > before:
		return "new invariant problems: %s" % [Invariants.check(w, defs)]
	return ""


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]
