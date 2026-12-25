extends SceneTree
## 0.94: the designer's audit (CLAUDE.md "0.94 (parity)").
##  1. Every item that isn't a raw resource is made by some process (the exceptions named, with why).
##  2. Rope twists from flax as from hemp and reeds; the lore writings are copied only by one who
##     knows the lore, at calligraphy 5, from paper and ink.
##  3. Villagers work a spell out alone by the player's rule and price (curious or ambitious only).
##  4. Villagers poison a household they hold a deep grudge against, out of sight, by the player's taint.
##  5. A villager on an overnight trip draws a tent from home (not a raid, not a short trip).
## tests/test_parity094.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_parity094.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Social := preload("res://sim/systems/social.gd")
const Parity := preload("res://sim/systems/parity.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const TripKit := preload("res://sim/systems/trip_kit.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-18T00:00:00Z"
## Items no recipe makes, on purpose: coin (the world's measure; minting it would unmake the economy),
## the writings calligraphy writes by command (written_plan, spell_scroll, written_map), the old
## per-building plans (converted to written_plan on load), hemp's stalks and retted hemp (a crop and
## the water's work), and staves and idols imbued for a spell (Casting.imbue makes them).
const EXEMPT := ["coin", "written_plan", "spell_scroll", "written_map", "hemp_stalks", "retted_hemp", "chest"]   # (0.99: a chest carried is a built chest taken up, systems/chest.gd)

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["every_item_is_craftable", "rope_and_copied_writings", "villagers_experiment",
			"villagers_poison_out_of_a_grudge", "an_overnight_trip_takes_a_tent", "a_household_makes_a_tent", "a_poisoning_in_sight_is_seen", "raiders_make_for_the_gate", "the_day_pass_runs"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _mentions(v, items: Dictionary, out: Dictionary) -> void:
	if v is String:
		if items.has(v):
			out[v] = true
	elif v is Dictionary:
		for k in v:
			_mentions(v[k], items, out)
	elif v is Array:
		for x in v:
			_mentions(x, items, out)


func every_item_is_craftable() -> String:
	var items := {}
	for id in defs.ids("items"):
		items[id] = true
	var made := {}
	var raw := {}
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var k := String(d.get("kind", ""))
		var gathered: bool = k in ["gather", "take", "clear"] or d.has("animal_work") or d.has("crop_work")
		for o in d.get("outputs", []):
			(raw if gathered else made)[String(o.item)] = true
		_mentions(d.get("finds", []), items, raw)
	for kind in ["crops", "animals"]:
		for id in defs.ids(kind):
			_mentions(defs.get_def(kind, id), items, raw)
	var missing := []
	for id in items:
		var d: Dictionary = defs.get_def("items", id)
		if made.has(id) or raw.has(id) or id in EXEMPT or String(id).begins_with("written_plan_") \
				or String(d.get("caster", {}).get("spell", "")) != "":
			continue
		missing.append(id)
	missing.sort()
	return "" if missing.is_empty() else "no recipe makes: " + ", ".join(missing)


func rope_and_copied_writings() -> String:
	if not defs.has("processes", "twist_flax_rope") or String(defs.get_def("processes", "twist_flax_rope").outputs[0].item) != "rope":
		return "no flax rope"
	var w := _world()
	var pc = w.entities[w.pc]
	pc.skills["calligraphy"] = 6.0
	Inventory.add(pc.inventory, "paper", 4)
	Inventory.add(pc.inventory, "ink", 2)
	var why: String = String(Work.check(w, defs, pc, "copy_staff_writing").why)
	if why == "":
		return "copied staff writing without the lore"
	pc.ai["lore"] = ["staffcraft"]
	why = String(Work.check(w, defs, pc, "copy_staff_writing").why)
	if why != "":
		return "with the lore, refused: " + why
	pc.skills["calligraphy"] = 2.0
	if String(Work.check(w, defs, pc, "copy_staff_writing").why) == "":
		return "copied at calligraphy 2"
	return ""


func villagers_experiment() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var orrin = _who(w, "Orrin")
	if hale == null or orrin == null:
		return "no Hale or Orrin"
	for e in [hale, orrin]:
		e.skills["magic"] = 3.0
	hale.ai["traits"] = ["curious", "ambitious"]
	orrin.ai["traits"] = ["steady", "timid"]
	var tries := 0
	var learned := 0
	var failed := 0
	var spells_before: int = hale.spells.size()
	for day in 400:
		w.time += Clock.DAY
		hale.ai.erase("experimented")
		var ev0: int = w.events.size()
		if Parity.experiment(w, defs, hale) == "":
			tries += 1
			for ev in w.events.slice(ev0):
				if ev.kind == "learned_spell":
					learned += 1
				elif ev.kind == "experiment_failed":
					failed += 1
		if Parity.experiment(w, defs, orrin) == "":
			return "a steady, timid villager experimented"
		if not hale.alive:
			break
	if tries == 0:
		return "Hale never tried in 400 days"
	if tries > 40:
		return "Hale tried %d times in 400 days: not rare" % tries
	if learned + failed != tries:
		return "%d tries but %d learned and %d failed" % [tries, learned, failed]
	if failed > 0 and hale.modifiers.filter(func(m): return String(m.get("source", "")).begins_with("experiment:")).is_empty():
		return "a failure cost nothing"
	print("  Hale: %d tries in 400 days, %d learned, %d failed (spells %d -> %d)" % [tries, learned, failed, spells_before, hale.spells.size()])
	return ""


func villagers_poison_out_of_a_grudge() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var hale = _who(w, "Hale")
	var bree = _who(w, "Bree")
	for e in [orrin, bree]:
		e.ai["lore"] = ["poison"]
		Inventory.add(e.inventory, "poison", 1)
		w.ledger_change("poison", 1)
		e.tier = 2
	if Parity.poison(w, defs, orrin) != "no grudge deep enough":
		return "poisoned with no grudge"
	Grudges.hold(w, defs, orrin, hale, "slight", 80.0)
	Grudges.hold(w, defs, bree, hale, "slight", 20.0)
	var done := false
	for day in 400:
		w.time += Clock.DAY
		if Parity.poison(w, defs, bree) == "":
			return "a light grudge poisoned"
		if Parity.poison(w, defs, orrin) == "":
			done = true
			print("  poisoned on day %d" % day)
			break
	if not done:
		return "never poisoned in 400 days"
	if Inventory.count(orrin.inventory, "poison") != 0:
		return "the vial wasn't spent"
	var tainted := []
	for s in w.structures:
		if s.has("poisoned"):
			tainted.append(s)
	if tainted.size() != 1 or not Places.area(w, Places.home_id(w, hale)).has_point(Vector2i(int(tainted[0].pos[0]), int(tainted[0].pos[1]))):
		return "not the homestead's store or well: %d tainted" % tainted.size()
	if w.events.filter(func(ev): return ev.kind == "tainted").is_empty():
		return "no tainted event"
	var bad: Array = Invariants.check(w, defs)
	return "" if bad.is_empty() else "invariants: " + str(bad.slice(0, 3))


func an_overnight_trip_takes_a_tent() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var area: Rect2i = Places.area(w, Places.home_id(w, hale))
	var st = Places.store(w, defs, hale, area)
	if st == null:
		return "no store at home"
	Inventory.add(st.storage, "tent", 2)
	w.ledger_change("tent", 2)
	var far := {"k": "forage", "x": hale.pos.x + 300, "y": hale.pos.y}
	var near := {"k": "forage", "x": hale.pos.x + 4, "y": hale.pos.y}
	var raid := {"k": "raid", "x": hale.pos.x + 300, "y": hale.pos.y}
	if TripKit.draw(w, defs, near, hale, {hale.id: true}).has("tent"):
		return "a short trip took a tent"
	if TripKit.draw(w, defs, raid, hale, {hale.id: true}).has("tent"):
		return "a raid took a tent"
	var got: Dictionary = TripKit.draw(w, defs, far, hale, {hale.id: true})
	if int(got.get("tent", 0)) != 1 or Inventory.count(hale.inventory, "tent") != 1:
		return "an overnight trip took no tent: %s" % str(got)
	if TripKit.draw(w, defs, far, hale, {hale.id: true}).has("tent"):
		return "a second tent for one who carries one"
	return ""


func a_household_makes_a_tent() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var area: Rect2i = Places.area(w, Places.home_id(w, hale))
	var st = Places.store(w, defs, hale, area)
	if Work.check(w, defs, w.entities[w.pc], "make_hide_tent").why.begins_with("Not known"):
		return "the player doesn't know the hide tent"
	if Trade.base_worth(defs, "tent") < 12.0:
		return "a tent is worth only %.1f" % Trade.base_worth(defs, "tent")
	for k in ["market", "hunters"]:
		if not defs.config.far.kinds[k].makes.any(func(m): return String(m.item) == "tent"):
			return "%s traders don't sell tents" % k
	Inventory.add(st.storage, "hide", 2)
	Inventory.add(st.storage, "poles", 3)
	w.ledger_change("hide", 2)
	w.ledger_change("poles", 3)
	HomeCrafts.member_day(w, defs, hale, area, 8.0)
	var tents := 0
	for s in Places.stores(w, defs, area):
		tents += Inventory.count(s.storage, "tent")
	if tents + Inventory.count(hale.inventory, "tent") != 1:
		return "no tent made at home: %d" % tents
	Inventory.add(st.storage, "hide", 2)
	Inventory.add(st.storage, "poles", 3)
	w.ledger_change("hide", 2)
	w.ledger_change("poles", 3)
	HomeCrafts.member_day(w, defs, hale, area, 8.0)
	if Inventory.count(st.storage, "hide") < 2:
		return "a second tent made: one is kept"
	var got: Dictionary = TripKit.draw(w, defs, {"k": "forage", "x": hale.pos.x + 300, "y": hale.pos.y}, hale, {hale.id: true})
	if int(got.get("tent", 0)) != 1:
		return "the tent made wasn't taken on a trip"
	var bad: Array = Invariants.check(w, defs)
	return "" if bad.is_empty() else "invariants: " + str(bad.slice(0, 3))


## In sight, the poisoner acts at a daytime hour; the player nearby sees it, and tells or confronts.
func _seen(choice: String, bold: bool) -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var hale = _who(w, "Hale")
	var pc = w.entities[w.pc]
	orrin.ai["lore"] = ["poison"]
	orrin.ai["traits"] = ["bold", "ambitious"] if bold else ["timid", "steady"]
	Inventory.add(orrin.inventory, "poison", 1)
	w.ledger_change("poison", 1)
	Grudges.hold(w, defs, orrin, hale, "slight", 80.0)
	var s = Parity.target(w, defs, Places.home_id(w, hale))
	if s == null:
		return "nothing to poison at the homestead"
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	orrin.tier = 1
	var planned := false
	for day in 400:
		w.time += Clock.DAY
		var r: String = Parity.poison(w, defs, orrin)
		if r == "planned":
			planned = true
			break
		if r == "":
			return "poisoned at once in sight"
	if not planned:
		return "never planned in 400 days"
	if s.has("poisoned"):
		return "done before its hour"
	pc.pos = at + Vector2i(3, 0)
	pc.action = null
	w.time = Clock.day(w.time) * Clock.DAY + 20 * 3600
	Parity.hour(w, defs)
	if not s.has("poisoned"):
		return "not done at its hour"
	var sp: Dictionary = Parity.spotted(w)
	if sp.is_empty() or int(sp.by) != orrin.id:
		return "the player didn't see it: %s" % str(sp)
	if w.events.filter(func(ev): return ev.kind == "poison_spotted").is_empty():
		return "no poison_spotted event"
	var before := Social.opinion(w, hale.id, orrin.id)
	var why: String = Parity.answer(w, defs, pc, choice)
	if why != "":
		return "the answer was refused: " + why
	if not Parity.spotted(w).is_empty():
		return "the card stays after an answer"
	if choice == "tell":
		if s.has("poisoned"):
			return "told, and still poisoned"
		if Social.opinion(w, hale.id, orrin.id) >= before:
			return "told, and Hale thinks no worse of Orrin"
		if Grudges.between(w, orrin.id, pc.id).is_empty():
			return "the poisoner holds no grudge for the telling"
	else:
		if not s.has("poisoned"):
			return "confronting threw the poison out"
		if bold and orrin.combat.is_empty():
			return "a bold poisoner didn't come at you"
		if not bold and Grudges.heat(Grudges.between(w, orrin.id, hale.id)) > 70.0:
			return "a timid poisoner's grudge didn't cool"
	return ""


func a_poisoning_in_sight_is_seen() -> String:
	for c in [["tell", false], ["confront", true], ["confront", false]]:
		var m := _seen(c[0], c[1])
		if m != "":
			return "%s (%s): %s" % [c[0], "bold" if c[1] else "timid", m]
	var w := _world()
	var pc = w.entities[w.pc]
	pc.ai["spotted"] = {"by": 1, "s": 1, "p": "x", "t": w.time, "until": w.time + 60}
	w.time += 3600
	Parity.hour(w, defs)
	if not Parity.spotted(w).is_empty():
		return "an unanswered sighting stays"
	return ""


## A guard village's ring (mapgen): a raider going for it routes round the walls to the gate; anyone
## else's route is as it was (the walls are walked through out of a fight, as ever).
func raiders_make_for_the_gate() -> String:
	var w := World.new()
	w.found(defs, 1, UTC, true, {"map": "made"})
	w._defs = defs
	var place := ""
	var walls := {}
	for p in w.map.places:
		var any := false
		for st in w.structures:
			if String(st.type) == "palisade" or String(st.type) == "palisade_ns":
				var at := Vector2i(int(st.pos[0]), int(st.pos[1]))
				if Rect2i(p.area).grow(8).has_point(at):
					any = true
		if any:
			place = String(p.id)
			break
	if place == "":
		return "no walled village on seed 1"
	var ring := Rect2i()
	for st in w.structures:
		var at := Vector2i(int(st.pos[0]), int(st.pos[1]))
		if String(st.type).begins_with("palisade") and Places.area(w, place).grow(8).has_point(at):
			var fp: Array = defs.get_def("structures", String(st.type)).footprint
			var r := Rect2i(at, Vector2i(int(fp[0]), int(fp[1])))
			ring = r if ring.size == Vector2i.ZERO else ring.merge(r)
			for dy in r.size.y:
				for dx in r.size.x:
					walls[at + Vector2i(dx, dy)] = true
	var inside := ring.get_center()
	var raider = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != w.pc:
			raider = o
			break
	var tried := 0
	var crossed := 0
	for k in 8:   # from eight ways round the ring, to its middle
		var a := TAU * k / 8.0
		var from := inside + Vector2i(roundi(cos(a) * (ring.size.x / 2 + 6)), roundi(sin(a) * (ring.size.y / 2 + 6)))
		if not w.map.ground_walkable(from):
			continue
		raider.pos = from
		raider.ai.erase("raid")
		var plain: Array = load("res://sim/systems/doors.gd").route(w, defs, raider, from, inside)
		raider.ai["raid"] = {"stage": "going", "place": place}
		var path: Array = load("res://sim/systems/doors.gd").route(w, defs, raider, from, inside)
		if path.is_empty():
			continue
		tried += 1
		# (0.95: walls block everyone's walking, so neither a villager's plain route nor a raider's
		# goes over the palisade: both come in by the gate)
		if plain.any(func(t): return walls.has(t)):
			crossed += 1
		if path.any(func(t): return walls.has(t)):
			return "a raider from %s goes over the wall: %s" % [from, path.filter(func(t): return walls.has(t)).slice(0, 3)]
	print("  routes: %d tried, %d plain ones crossed a wall" % [tried, crossed])
	if tried < 3:
		return "too few routes to tell (%d tried)" % tried
	if crossed > 0:
		return "%d villagers' routes went over the wall (walls block everyone)" % crossed
	return ""


func the_day_pass_runs() -> String:
	var w := _world(11)
	for day in 3:
		w.time += Clock.DAY
		Parity.day(w, defs)
	var bad: Array = Invariants.check(w, defs)
	return "" if bad.is_empty() else "invariants: " + str(bad.slice(0, 3))
